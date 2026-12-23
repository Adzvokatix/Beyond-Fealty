--  (The pragma: a table by kind that names every kind, Carry_Table and Cell_Table, is an error when it
--  is one short at its end, which is where a new kind goes; without it this compiler only warns and
--  the program stops when it starts.  src/castle-rows.ads has the note.)
pragma Warning_As_Error ("too few elements*");
with Interfaces;
with Castle.Blocks;
with Castle.Math;   use Castle.Math;
with Castle.Bodies;
with Castle.Hash;
with Castle.Nav;
with Castle.Deer;
with Castle.Buildings;
with Castle.Construction;
with Castle.Equipment;
with Castle.Workrooms;
with Castle.Canvas;
with Castle.Caravan;
with Castle.Rack_Delivery;
with Castle.Piles;
with Castle.Poses;
with Castle.Arable;
with Castle.Maps;
with Castle.Fisher_Huts;
with Castle.Fishing_Banks.Lake_Shores;
with Castle.Fishing_Grounds;
with Castle.Hunting_Grounds;
with Castle.Angling;

--  The colony: the band, what each of them is doing and carrying, the
--  homestake, the paths, the stockpiles and the bushes they pick, on a
--  clock of its own.  It decides; Castle.Serfs only shows it.
--
--  The clock runs in fixed steps, Tick_Hz to a second at normal speed (the
--  game passes real seconds times its speed, nothing when paused), so the
--  same start gives the same colony whatever the frame rate.  Each member
--  is a small machine: think, walk a route (Castle.Nav), work, carry,
--  store.  What two of them could both go for (a bush, room in a stockpile
--  cell) is reserved by the first, and a goal that can't be reached is left
--  alone for a while instead of being tried every step.
--
--  The world is read and changed through the game (Set_World): picking a
--  bush, laying a path and raising the stake are block edits like the
--  player's own, so they are saved, drawn and walked on like any other.
--
--  The player says where (the stake, paths, stockpiles), the jobs say who:
--  a gatherer looks for the ripe bush nearest it, weighed toward the stake
--  (the stake's priority gradient), picks it into its basket, and carries
--  a full basket (or what it has, when nothing ripe is in reach) to the
--  nearest stockpile cell with room.  Picked bushes grow their berries back
--  in Regrow_Days, but not in winter.  Main thread only.
package Castle.Colony is

   ------------------------------------------------------- the world it works in

   type Block_Reader is access function (Bx, By, Bz : Integer) return Castle.Blocks.Block;
   type Block_Writer is access procedure (Bx, By, Bz : Integer; B : Castle.Blocks.Block);
   type Version_Reader is access function (CX, CY : Integer) return Natural;   --  0: not loaded

   procedure Set_World (Read : Block_Reader; Write : Block_Writer; Version : Version_Reader;
                        Frame : Block_Writer := null; Weather_Seed : Castle.Hash.U64 := 1;
                        Land : Castle.Maps.World := (others => <>));
   --  Frame receives the blocks of a detached timber frame for drawing.
   --  The simulation keeps its progress in the blueprint and its floor in the ground.
   --  The routes come from Castle.Nav, whose source is set apart.

   --  The water map is borrowed from the host. A made-up world
   --  without a river map cannot offer fishing.
   package Fishing is
      subtype Ground_Id is Castle.Fishing_Grounds.Ground_Id;
      --  The host supplies the current cover from the world's saved
      --  climate before advancing work. Ice never erases a permission.
      procedure Set_Ice (Cover : Float);
      function Frozen (Target : Vec3) return Boolean;
      type Fallen_Catch is record
         Place : Vec3;
         Count : Natural := 0;
      end record;
      --  The reserve counts landed fish, even between storage sites.
      function On_Hand return Natural;
      function Fallen return Natural;
      function On_Ground (K : Positive) return Fallen_Catch;
      --  Uncollected fish from a hand delivery, independent of the
      --  rod and the life of the porter. K is a view index only.
      type Rod_View is record
         State    : Castle.Angling.Loan;
         Base     : Castle.Poses.Frame;
         Progress : Float := 0.0;
         Target   : Vec3 := (0.0, 0.0, 0.0);
         Catch    : Boolean := False;
         Lake_Fish : Natural := 0;  --  still on this line, including on the ground
         Raise_By : Float := 0.0;   --  clearance above the rack, independent of the hand motion
      end record;
      function Rod (Which : Castle.Angling.Slot) return Rod_View;
      function Borrowed (I : Positive) return Natural;
      function Behind (Base : Vec3) return Boolean;
      function Marked (Id : Ground_Id) return Castle.Fishing_Grounds.Ground;
      function At_Bank (X, Y : Float) return Natural;
      function Survey (X, Y : Float) return Castle.Fishing_Banks.Bank;
      function Confirm (Id : Ground_Id; Rod : Castle.Fishing_Grounds.Rod_Id)
                        return Castle.Fishing_Banks.Finding;
      procedure Permit (X, Y : Float; Id : out Natural);
      procedure Withdraw (Id : Ground_Id);
      function Refusal return String;
   end Fishing;

   package Fisheries is
      package Shore renames Castle.Fishing_Banks.Lake_Shores;
      function Nearby (X, Y : Float) return Boolean;
      function Site_At (Z : Positive) return Shore.Site;
      function Hut_At (Z : Positive) return Natural;  --  zero while awaiting a building slot
      function Has_Rack (H : Positive) return Boolean;  --  delivered and assembled in house H
      function Layout (H : Positive) return Castle.Fisher_Huts.Plan;  --  for a surveyed hut only
      function Worker (H : Positive) return Natural;
      function Post_Of (I : Positive) return Natural;
      function On_Hooks (H : Positive) return Natural;
      function Collector (H : Positive) return Natural;  --  one porter until the catch leaves the rack
      function Has_Catch (H : Positive) return Boolean;  --  also a committed catch on its way
      function Paused (H : Positive) return Boolean;
      procedure Set_Paused (Z : Positive; Pause : Boolean; Changed : out Boolean);
      function Preview (X, Y : Float; Way : Shore.Front_Way) return Shore.Site;
      --  Does the survey and checks the land. Read Refusal for the
      --  current warning. Full route tests are reserved for the click.
      function Present return Boolean;
      function Valid return Boolean;
      --  An order reserves the exact lot and fishing place. A second
      --  order can withdraw it only while there is no work in progress.
      procedure Reserve (X, Y : Float; Way : Shore.Front_Way; Z : out Natural);
      procedure Withdraw (Z : Positive; Removed : out Boolean);
      function Refusal return String;
   end Fisheries;

   procedure Set_Ground_Stacks (N : Natural);
   function Ground_Stacks return Natural;
   --  The colony's own ground: the host has in, or is bringing in, every
   --  stack within N stacks of the stake's (counted stack to stack), and
   --  the colony reads no ground beyond them, whatever else is loaded: it
   --  indexes, searches and lays out nothing there, and its routes keep to
   --  them (Castle.Nav.Within_Stacks).  So a colony comes out the same
   --  whether its host holds that ground alone (the runner), what the
   --  camera has passed over besides (the game as it was), or the whole map
   --  (the game since 2026-11-14; colony_run --ground-stacks 400 ends in
   --  the very state of a run on the colony's own ground, and
   --  tools/stress.sh holds it to that).  Until it is called the colony
   --  reads whatever is loaded (checks on made-up worlds).  A statement of
   --  the host's, not the colony's state: Reset leaves it, nothing saves it.
   --  What the player plans is not the band's doing and is read from all
   --  the ground that is held: the line of a path shown and counted, the
   --  ground inside a round of paths.  A zone or a path so marked further
   --  out widens Ground_Reach_M, and the band goes there once the host has
   --  said that ground is its own.
   --  The stacks to bring in are those within Integer (Ground_Reach_M / 8)
   --  + 5 of the stake's, and never fewer than were once in.

   --  Trees come from the generator (in the game, Castle.Flora): one at
   --  most to each Tree_Cell_B x Tree_Cell_B cell of block columns.  The
   --  colony asks for the trees whose trunks stand in the stacks it looks
   --  through, and for a tree's own blocks when it is felled.
   type Tree_Kind is (Broadleaf, Conifer, Apple);
   type Tree_Info is record
      Valid   : Boolean   := False;
      Kind    : Tree_Kind := Broadleaf;
      Bx, By  : Integer   := 0;   --  the trunk's south-west column (blocks)
      Bz      : Integer   := 0;   --  its first block above the ground
      Trunk_W : Integer   := 1;   --  blocks square
      Trunk_H : Integer   := 0;   --  blocks
   end record;
   Tree_Cell_B : constant := 16;   --  Castle.Flora.Tree_Cell (the game checks they agree)
   type Tree_Finder is access function (I, J : Integer) return Tree_Info;
   type Tree_Shaper is access procedure
     (I, J  : Integer;
      Visit : not null access procedure (Bx, By, Bz : Integer; M : Castle.Blocks.Material));
   --  Every block the tree of cell (I, J) was generated with (trunk,
   --  branches, crown), whatever stands there now.
   procedure Set_Trees (Find : Tree_Finder; Shape : Tree_Shaper);

   ------------------------------------------------------- the clock

   Tick_Hz : constant := 20;
   Tick_S  : constant := 1.0 / Tick_Hz;

   procedure Advance (Seconds : Float; Hours : Long_Float; After_Tick : access procedure := null);
   --  Seconds of colony time (real seconds times the game's speed) are run
   --  as whole steps, the rest kept for next time.  Hours: the game clock
   --  now, for what grows back by the day.
   --  After_Tick lets a check inspect each step without changing the
   --  accumulation of fractional seconds or the schedule of ground updates.
   function Ticks return Natural;
   function Blend return Float;   --  how far into the next step (0 .. 1), to draw between steps

   ------------------------------------------------------- things carried and stored

   type Item_Kind is (Nothing, Berries, Wood, Stone, Water, Straw, Meat, Hide, Carcass,
                      Vegetables, Apples, Sticks, Grain, Earth, Salt, Ladder, Ration_Bread, Seed_Grain, Vegetable_Seed, Hay, Honey, Wax, Fish);
   --  Berries are counted in handfuls, wood in logs (a metre long, carried
   --  one at a time on the shoulder), straw in sheaves (a block of tall
   --  grass each), stone in stones (a block of boulder each, carried in the
   --  porter's sack), meat in pounds (in joints, until 2026-11-12, and still
   --  with curing off: "The lord's cart", below) and hides one a deer.
   --  Water is counted in pails: porters draw it into the storehouse's
   --  water barrels. Households draw cups from a pail (Set_Drinking). A
   --  carcass is carried (across the shoulders), never stored: it is
   --  butchered at the stockpile, into meat and a hide.  Vegetables are
   --  wild roots and greens, one plant pulled each; apples are picked one by
   --  one.  Sticks are an armful of dead wood picked up under a tree, for the
   --  fire: never stored, carried straight to it.  Grain is counted in
   --  handfuls; nobody gathers it for itself: it comes in with the straw
   --  (see Grain_Per_Plant).  Earth keeps its old ordinal for reading
   --  saves. Levelling needs labour but creates no freight.
   --  Salt is counted in pounds: it comes from the lord's cart, a sackful
   --  at a time, and is used up as deer are butchered.  A ladder is a
   --  ladder: made at a stockpile by a builder with a roof to thatch,
   --  carried over the shoulder, stood against the house, and stored again.
   --  Travel bread comes in portions. Seed sacks have their own places
   --  so neither cook nor stockhand can mistake seed for pot grain.
   --  An orchard counts honey by the pot and beeswax by the cake.
   --  (Saved by position: new kinds go on the end.)
   subtype Cart_Provision is Item_Kind range Ration_Bread .. Vegetable_Seed;
   subtype Sowing_Seed is Item_Kind range Seed_Grain .. Vegetable_Seed;
   subtype Hive_Goods is Item_Kind range Honey .. Wax;
   type Provision_Counts is array (Cart_Provision) of Natural;
   Portions_Per_Ration : constant := 12;
   Opening_Stores : constant Provision_Counts :=
     [Ration_Bread => 60 * Portions_Per_Ration, Seed_Grain => 60, Vegetable_Seed => 20];

   function Carry_Limit (K : Item_Kind) return Natural;   --  the most of it carried at once
   function Cell_Limit (K : Item_Kind) return Natural;    --  and the most a stockpile's place holds
   --  (meat's: by the pound, or with curing off by the joint, as below)
   Carry_Table : constant array (Item_Kind) of Natural :=
     [Nothing => 0, Berries => 30, Wood => 1, Stone => 4, Water => 2, Straw => 6, Meat => 4, Hide => 2,
      Carcass => 1, Vegetables => 12, Apples => 20, Sticks => 1, Grain => 30, Earth => 16, Salt => 20, Ladder => 1,
      Ration_Bread => 10 * Portions_Per_Ration, Seed_Grain => 30, Vegetable_Seed => 20, Hay => 6, Honey => 6, Wax => 8, Fish => 2];
   Cell_Table : constant array (Item_Kind) of Natural :=
     [Nothing => 0, Berries => 120, Wood => 20, Stone => 40, Water => 10, Straw => 40, Meat => 20, Hide => 20,
      Carcass => 0, Vegetables => 60, Apples => 80, Sticks => 0, Grain => 120, Earth => 64, Salt => 240, Ladder => 2,
      Ration_Bread => 30 * Portions_Per_Ration, Seed_Grain => 120, Vegetable_Seed => 80, Hay => 40, Honey => 24, Wax => 32, Fish => 12];

   function Name (K : Item_Kind) return String;   --  "berries"

   ------------------------------------------------------- the homestake

   Arrivals : constant := 13;
   --  How many arrive when the stake is raised, unless a start says otherwise
   --  (John, 2026-11-17: "When the player places the homestake, a
   --  "messenger" is sent to the retinue of serfs and an advisor who will
   --  assist the player throught the game ... So we need 13 starting serfs,
   --  basically the player begins by delegating the tasks, as we have
   --  done").  The reference runs and the stress test say --band 6: the
   --  band every figure before then was measured with.
   --  The household opening keeps the original thirteen working serfs.
   --  The other residents share their stores and the one kit cart.
   Spouses : constant := 5;
   Children : constant := 7;
   Retinue_Size : constant := Arrivals + Spouses + Children + 2;
   Retinue_Day : constant := 19.0;             --  fifth day of summer, spring starts on day zero
   type Household_Role is (Core_Serf, Working_Spouse, Young_Child, Priest, Lord, Grown_Child);
   subtype Worker_Role is Household_Role with Static_Predicate =>
     Worker_Role in Core_Serf | Working_Spouse | Grown_Child;
   Childhood_Days : constant := 60;  --  one year for the children of the retinue
   function Role_Of (I : Positive) return Household_Role;
   function Household_Of (I : Positive) return Natural;   --  0 in the original bands
   function Household_Start return Boolean;
   function Can_Work (I : Natural) return Boolean;       --  a living villager of working age

   --  A request sends the priest to hear one household. Only the
   --  delivered observation is public. A later change of circumstances
   --  never rewrites what was heard.
   type Counsel_Stage is (No_Word, On_Rounds, Returning_Word, Word_Ready, No_Contact);
   type Household_Need is (Empty_Stomach, Bare_Bed, At_Camp_Bed, Under_Roof);
   type Counsel_View is record
      Stage   : Counsel_Stage := No_Word;
      Witness : Natural := 0;
      Need    : Household_Need := At_Camp_Bed;
      Day     : Natural := 0;
   end record;
   function May_Ask_Counsel (I : Natural) return Boolean;
   procedure Request_Counsel (I : Positive);
   function Counsel return Counsel_View;

   --  The physical exchange at either end of the walk. Partner is a
   --  ground position. An active worker never drops a task to gesture.
   type Conversation_View is record
      Active, Speaking : Boolean := False;
      Partner : Vec3 := (0.0, 0.0, 0.0);
      Phase : Float := 0.0;
   end record;
   function Conversation (I : Positive) return Conversation_View;

   procedure Place_Stake (Ground : Vec3; Band_Size : Positive; Seed : Castle.Hash.U64; Post : Boolean := True;
                          As_Read : Boolean := False; With_Households : Boolean := False);
   --  Ground: a point on the ground (metres).  Raises the stake there (a
   --  post 1.75 m tall) and the band arrives round it, every one of them
   --  unassigned unless With_Households selects the retinue and its
   --  opening work in place of Band_Size. Once per colony.  Post False (the square's: see "the
   --  homestake and the campfire one"): no post is raised, and the stake's
   --  place is the corner of blocks nearest Ground.  As_Read (with Post
   --  False): Ground's height is the ground's own there, as whoever asks has
   --  read it under whatever stands or hangs over it; else the ground is
   --  looked for near that height, and the highest solid thing within 2 m
   --  over it is taken (a bough, a tree's top).
   function Has_Stake return Boolean;
   function Stake return Vec3;            --  the foot of the post

   ------------------------------------------------------- the band

   Max_Members : constant := 48;
   type Job_Kind is (Unassigned, Gatherer, Forester, Hunter, Porter, Cook);
   --  Gatherers pick berries; a forester fells a tree and carries every
   --  log of it home before felling the next (its logs are its own: no one
   --  else touches them); porters fetch straw first (tall grass cut, for
   --  the thatch) up to its reserve, then stone (prised off boulders) as it
   --  is wanted, and never carry wood; hunters hunt deer (below); the cook
   --  keeps the camp (below).
   type Act is (Standing, Walking, Picking, Putting_Down, Chopping, Sneaking, Aiming, Eating, Sleeping,
                Stirring, Eating_Seated, Dead);
   --  what the body is doing (Eating_Seated: on a seat log at the fire)

   --  Who directs whom.  Everyone who acts on the colony is an actor: the
   --  player, or a member of the band (the player's own character will be
   --  one of those).  Each member records who delegated its work: the actor
   --  who gave it its job, or no one, for the unassigned and for a job it
   --  took up on its own (the band's first cook).  Nothing reads it yet: it
   --  is there for the trades whose holders direct helpers, and for whom a
   --  person answers to.  Delegation runs only downward.
   subtype Actor is Integer range -1 .. Max_Members;
   The_Player : constant Actor := -1;
   No_One     : constant Actor := 0;      --  1 .. Max_Members: that member

   function Members return Natural;
   function Genome_Of (I : Positive) return Castle.Bodies.Genome;
   function Name_Of (I : Positive) return String;
   function Job_Of (I : Positive) return Job_Kind;
   procedure Set_Job (I : Positive; J : Job_Kind; By : Actor := The_Player);
   --  By: who gives it the job (its director from now on; no one, for Unassigned).
   function Director_Of (I : Positive) return Actor;
   --  Kit_For describes the whole trade. Requested_Kit is the actual
   --  current errand. Ownership only changes at a rack or hand-off.
   procedure Set_Task_Tools (On : Boolean);
   --  Return loans before bed and leave the ladle until cooking.
   procedure Set_Night_Rack (On : Boolean);
   function Tools_By_Duty return Boolean;
   --  A shovel is a crew loan. Older games have only the six trade tools.
   procedure Set_Site_Tools (On : Boolean);
   function Site_Tools return Boolean;
   --  Cut standing grass and wild grain with a borrowed sickle.
   procedure Set_Sickles (On : Boolean);
   function Sickles return Boolean;
   --  Keep a crew errand through the last tick of a tool return.
   procedure Set_Rack_Orders (On : Boolean);
   function Rack_Orders return Boolean;
   procedure Set_Climbing (On : Boolean);
   function Climbing return Boolean;
   procedure Set_Ladder_Handling (On : Boolean);
   function Ladder_Handling return Boolean;
   --  Keep a freshly cut log at the stockpile during a change of tools.
   procedure Set_Ladder_Logs (On : Boolean);
   function Ladder_Logs return Boolean;
   --  Put shared tools back when the last supply order is filled.
   procedure Set_Idle_Returns (On : Boolean);
   function Idle_Returns return Boolean;
   --  Bring back a spare ladder without borrowing a builder's roll.
   procedure Set_Ladder_Returns (On : Boolean);
   function Ladder_Returns return Boolean;
   --  Step up to a reachable post or joint on the timber frame.
   procedure Set_Frame_Steps (On : Boolean);
   function Frame_Steps return Boolean;
   --  Peg a camp gable on low supports, then lift it as a unit.
   procedure Set_Gable_Lifts (On : Boolean);
   function Gable_Lifts return Boolean;
   --  Housing beside a forest stockpile can precede the lumber designation.
   procedure Set_Forest_Frontage (On : Boolean);
   function Forest_Frontage return Boolean;
   --  Before unhitching, keep the swing and the walk clear of stores and hearths.
   procedure Set_Clear_Turns (On : Boolean);
   function Clear_Turns return Boolean;
   --  The team waits on the road while its handler fetches the camp crock.
   procedure Set_Wait_For_Crock (On : Boolean);
   function Wait_For_Crock return Boolean;
   --  Walk round the parked team and load the crock over the cart side.
   procedure Set_Crock_Steps (On : Boolean);
   function Crock_Steps return Boolean;
   --  Stockhands approach either side of the bed and walk clear of the team with freight.
   procedure Set_Cargo_Steps (On : Boolean);
   function Cargo_Steps return Boolean;
   --  Approach stacks by the end of a log or tie, leaving room to lift.
   procedure Set_Stack_Steps (On : Boolean);
   function Stack_Steps return Boolean;
   --  Compare a work route with the same ground before site stacks
   --  were considered. Reconstructed from deliveries, no saved flag.
   procedure Set_Site_Detours (On : Boolean);
   function Site_Detours return Boolean;
   --  Set freight directly onto a house stack when a clear end is accessible.
   procedure Set_Site_Drops (On : Boolean);
   function Site_Drops return Boolean;
   --  A stockhand walking from stores can use the same receiving stack.
   procedure Set_Hand_Drops (On : Boolean);
   function Hand_Drops return Boolean;

   --  Compare a forester's loose log with available work on a lumber
   --  camp house. The comparison and observations are not saved.
   procedure Set_Camp_Choices (On : Boolean);
   function Camp_Choices return Boolean;
   type Work_Bid is record
      Urgency, Fit, Seconds, Habit : Float := 0.0;
   end record;
   function Work_Score (Bid : Work_Bid) return Float;
   type Camp_Choice is record
      Serial, House, Pile : Natural := 0;
      Build, Haul : Work_Bid;
      Chose_House, Routed : Boolean := False;
   end record;
   function Last_Choice (I : Positive) return Camp_Choice;

   type Hand_Delivery is record
      Site, Wanted : Natural := 0;
      Direct, Lowering : Boolean := False;
   end record;
   function Door_Load (I : Positive) return Hand_Delivery;
   function Ladder_Claim (I : Positive) return Natural;
   function Making_Ladder (I : Positive) return Boolean;
   function Kit_For (J : Job_Kind) return Castle.Equipment.Kit;
   function Requested_Kit (I : Positive) return Castle.Equipment.Kit;
   function Owned_Kit (I : Positive) return Castle.Equipment.Kit;
   function Claimed_Kit (I : Positive) return Castle.Equipment.Kit;
   function Kit_Supply return Castle.Equipment.Counts;
   function Kit_On_Rack return Castle.Equipment.Counts;
   --  The units on the belt and hooks travel with the individual tool.
   --  A delivery in hand is counted separately from the porter's own kit.
   function Tool_Uses (I : Positive) return Castle.Equipment.Counts;
   function Hook_Uses (T : Castle.Equipment.Tool; Slot : Positive) return Natural;
   function Tool_In_Transit (I : Positive) return Castle.Equipment.Kit;
   function Tool_Services return Natural;
   function Tool_Deliveries return Natural;
   function Tools_Made return Castle.Equipment.Counts;
   function Tools_Short return Castle.Equipment.Counts;
   function Bench_Built return Boolean;
   function Bench_Wood return Natural;
   function Table_Wood (H : Positive) return Natural;
   --  Designate existing housing as a craft quarter. One carpenter works
   --  in one croft. Site zero is the outdoor bench at the stockyard.
   procedure Set_Craft_Quarter (Z : Positive; On : Boolean);
   function Craft_Quarter (Z : Positive) return Boolean;
   function Carpenter_House return Natural;
   function Bench_Site return Natural;
   function Has_Bench (H : Natural) return Boolean;
   function Bench_Place (H : Natural) return Vec3;
   function Bench_Across (H : Natural) return Vec3;
   --  The indoor bench stays put. The shed takes bulky work once roofed.
   function Shed_Of (H : Positive) return Castle.Equipment.Shed_Stage;
   function Room_Of (H : Positive) return Castle.Equipment.Room_Stage;
   function Room_Plan (H : Positive) return Castle.Workrooms.Plan;
   function Rack_Logs (H : Positive) return Castle.Equipment.Rack_Count;
   function Shed_Place (H : Positive) return Vec3;
   --  Height at the front drip line, measured above the pad.
   --  A gable facing the street has no eave across the trestle.
   function Shed_Eave (H : Positive) return Float;
   function Shed_Access (H : Positive) return Boolean;
   function Store_Of (H : Positive) return Castle.Workrooms.Timber_Store;
   function Store_Plan (H : Positive) return Castle.Workrooms.Store_Plan;
   --  While taking, this slot is still paid to the house. Draw its log
   --  only in the hands. While putting, the carrier still owns it.
   type Rack_Transfer is record
      House : Natural := 0;
      Outside, Stowing : Boolean := False;
      Slot : Castle.Workrooms.Shelf := 1;
      Progress : Float range 0.0 .. 1.0 := 0.0;
   end record;
   function At_Log_Rack (I : Positive) return Rack_Transfer;
   function At_Shed return Boolean;
   function Bench_At return Vec3;
   function Bench_Order return Castle.Equipment.Project;
   --  A single log claimed against the current workshop order.
   type Timber_Phase is (No_Trip, Collecting_Log, Lifting_Log, Carrying_Log, Staging_Log);
   type Timber_View is record
      Phase : Timber_Phase := No_Trip;
      Hand, House : Natural := 0;
      Order : Castle.Equipment.Project := Castle.Equipment.No_Project;
   end record;
   function Workshop_Delivery return Timber_View;
   procedure Set_Workshop_Supply (On : Boolean);  --  off replays the earlier handoff
   --  A table travels in pieces, a stool as a whole. One order at
   --  a time can wait on the trestle, on the ground or in a hand.
   function Wants_Table (H : Positive) return Boolean;
   function Has_Table (H : Positive) return Boolean;
   function Has_Stool (H : Positive) return Boolean;
   function Wants_Stool (H : Positive) return Boolean;
   --  One shelf per equipped resident, fixed to the back wall above
   --  the foot of the bed. Shelved gear remains part of Owned_Kit.
   function Has_Shelf (H : Positive; Second : Boolean := False) return Boolean;
   function Wants_Shelf (H : Positive; Second : Boolean := False) return Boolean;
   function Shelf_Place (H : Positive; Second : Boolean := False) return Vec3;
   function Shelf_Hook (H : Positive; Second : Boolean; T : Castle.Equipment.Tool) return Vec3;
   function Shelved_Kit (I : Positive) return Castle.Equipment.Kit;
   --  One shared stool per home. The claim covers the trip with the bowl.
   type Meal_Phase is (Away, Taking_Stew_Home, At_Table);
   function Home_Meal (I : Positive) return Meal_Phase;
   function Diner (H : Positive) return Natural;
   function Stool_Place (H : Positive) return Vec3;
   function Rising_From_Table (I : Positive) return Boolean;
   function Table_Place (H : Positive) return Vec3;
   --  The covered hearth uses one surplus log on a freezing evening.
   --  The family keeps its shelter whether or not it has fuel.
   procedure Set_Home_Fires (On : Boolean);
   function Hearth_Place (H : Positive) return Vec3;
   function Hearth_Hours (H : Positive) return Float;
   function Hearth_Tend (H : Positive) return Float;
   function Hearth_Hand (H : Positive) return Natural;
   function Table_Stance (H : Positive) return Vec3;
   --  Three paid shelf bays share a top board for finished joinery.
   --  One place per kind. A reservation stays on the board until lifted.
   procedure Set_Furniture_Reserve (On : Boolean);
   function Furniture_Reserve return Boolean;
   function Furniture_Store (Kind : Castle.Equipment.Furniture) return Natural;
   type Furniture_Rack is record
      Ready : Boolean := False;
      Centre, Into : Vec3 := (0.0, 0.0, 0.0);
   end record;
   Rack_Top_M : constant := 1.55;
   function Finished_Rack (H : Natural; Kind : Castle.Equipment.Furniture := Castle.Equipment.Make_Table)
                           return Furniture_Rack;
   function Furniture_Place (Rack : Furniture_Rack; Kind : Castle.Equipment.Furniture) return Vec3;
   type Table_Phase is (No_Bundle, Packed, Collecting, Lifting_Table, Carrying_Table, Setting_Table, Stowing);
   type Table_View is record
      Phase : Table_Phase := No_Bundle;
      Kind : Castle.Equipment.Furniture := Castle.Equipment.Make_Table;
      Hand, Source, Home : Natural := 0;
      From_Store, To_Store : Natural := 0;
      Second : Boolean := False;
      Place : Vec3 := (0.0, 0.0, 0.0);
      Progress : Float := 0.0;
   end record;
   function Table_Delivery return Table_View;
   procedure Set_Tool_Making (On : Boolean);
   --  Scenario controls. One unit per use in play, zero for the older rules.
   subtype Wear_Rate is Natural range 0 .. 10_000;
   procedure Set_Tool_Wear (Rate : Wear_Rate);
   --  Reserved tools stay on the rack until their owner lifts them.
   --  Kit_On_Rack counts every unissued tool, including those in transit.
   --  Only those actually set out at the live counter can be borrowed.
   function Rack_Stock return Castle.Equipment.Counts;
   type Rack_Action is (Waiting, Fetching, Lifting_Load, Bearing, Lowering, Assembling);
   type Rack_View is record
      Shipment : Castle.Rack_Delivery.Shipment;
      Action : Rack_Action := Waiting;
      On_Bed : Castle.Caravan.Rack_Cargo := [others => False];
      Place : Vec3 := (0.0, 0.0, 0.0);
      Turn, Progress : Float := 0.0;
      From_Cart : Boolean := False;
   end record;
   function Rack_Work return Rack_View;
   function Kit_Rack return Vec3;
   function At_Store_Rack (Base : Vec3) return Boolean;
   function Rack_Across return Vec3;
   function Kit_Hook (T : Castle.Equipment.Tool) return Vec3;
   function Kitchen_And_Kit (I : Positive) return Castle.Equipment.Hand_Work;
   function Where (I : Positive) return Vec3;          --  the feet, between steps (Blend)
   function Doing (I : Positive) return Act;
   type Bowl_Kind is (No_Bowl, Stew, Raw);
   function Bowl_Of (I : Positive) return Bowl_Kind;
   --  What member I holds a bowl of (drawing only: John, 2026-11-24, "let's also add a bowl for eating
   --  when they pick up food from the pot or the stores"): stew, from the pot, carried to its place at
   --  the fire and eaten; or raw food taken from a stockpile and eaten at its edge.  Not what it eats of
   --  what it carries (berries from its basket).
   function Digging (I : Positive) return Boolean;
   --  Member I moves earth (drawing only: John, 2026-11-24, "a shovel animation for terraforming
   --  dirt"): making a patch of the camp's ground ready or laying a metre of path (Tamping), or levelling
   --  a patch of a house's ground (Raising at a patch); not laying stone for the square's walls, nor
   --  raising timber, making a ladder or fitting out.
   function Laying_Stable (I : Positive) return Boolean;
   --  Member I is at a bout of the stable's building with its ground made level: laying its timber, its
   --  daub or its thatch, no earth moved (drawing only, counted at most once a colony step and kept apart
   --  from what the step itself counts).
   function Shovelling (I : Positive) return Boolean;
   --  Shovelling means work with the blade. Stable frames and
   --  stone-only footings can share the work state without a shovel.
   --  The game's --no-earth-shovels shows the earlier Digging pose.
   function Dig_Phase (I : Positive) return Float;
   function Mucking_Phase (I : Positive) return Float;  --  0 .. 1 lifting soiled litter, -1 otherwise
   function Bedding_Phase (I : Positive) return Float;  --  0 .. 1 spreading a sheaf in a stall, -1 otherwise
   --  Two shovel strokes per levelling bout. Negative outside earthwork.
   function Work_Spot (I : Positive) return Vec3;      --  where the hands go, picking or putting down
   function Building_Work (I : Positive) return Castle.Construction.Stroke;
   --  The partner catching a loosened roof bundle, or zero.
   function Passes_To (I : Positive) return Natural;
   function On_Work_Step (I : Positive) return Boolean;
   function Fork_Clear (I : Positive; Work : Castle.Construction.Stroke) return Boolean;
   --  High stable course with a level footprint for the portable step.
   function Felling_Work (I : Positive) return Castle.Construction.Axe_Stroke;
   --  The material the builder is fitting and the next block's centre.
   --  Progress reaches one only when the builder actually lays the bout.
   function Carrying (I : Positive) return Item_Kind;
   function Carried (I : Positive) return Natural;
   function Crock_Of (I : Positive) return Natural;   --  stew points in a stockhand's hands
   function Status (I : Positive) return String;       --  "picking berries", "taking 30 berries to the stockpile"

   type Route_View is access constant Castle.Nav.Route;
   function Route_Of (I : Positive) return Route_View;
   function Leg_Of (I : Positive) return Positive;     --  walking between route points Leg and Leg + 1

   ------------------------------------------------------- paths

   --  The player plans a path; the band lays it (John, 2026-11-10: "the
   --  path should work the same way, the player plans it the serfs build
   --  it").  Lay_Path marks a path Path_Width_M wide along the ground;
   --  from then on that ground is a path's (no zone takes it, and zones
   --  are laid out along it), though it is grass still.  The band lays it a
   --  metre at a time (Tamp_S a metre: what grows on it cut and the top of
   --  the ground turned to footpath, each metre all at once), as an extra
   --  task, the camp's building first (Extra_Hands).  Which metres are
   --  still to lay is read from the ground itself, so a bit dug up is laid
   --  again.
   --
   --  A path is laid a stretch to a serf (John, 2026-11-11: "when a serf
   --  starts compacting a road they are assigned a stretch, say 20m for
   --  example").  A path is kept as stretches of Path_Stretch_M (the last
   --  what is left; a shorter click is a stretch of its own).  Whoever
   --  starts on a path is given a stretch nobody has, the one with the
   --  least way to it, weighed toward the stake: it is that serf's alone,
   --  and it lays it from end to end.  Then it goes back to its own work
   --  (and may be given another when it next has empty hands and there is a
   --  place for it); only if its stretch was short does it go on to another
   --  nobody has, till it has laid Path_Stretch_M metres.  Leaving for
   --  anything else (to eat, to sleep, for the camp) gives its stretch up.
   --  So a path takes as many serfs at once as it has stretches, and no
   --  more than Extra_Hands allows.
   --
   --  The colony's ground reaches as far as any stretch still to lay
   --  (Ground_Reach_M).  With the band's labour off (Set_Labour) a path is
   --  laid the moment it is marked, as it used to be.
   Path_Width_M   : constant := 1.0;
   Path_Stretch_M : constant := 20.0;
   --  What a block column is to a path (2026-11-27): the one test of whether a column of a path is
   --  turned to footpath, which stood written out four times (For_Path_Work, Column_To_Lay,
   --  Lay_Path with the band's labour off, the housing pull's check).  Col_To_Lay: earth, turned;
   --  Col_Under_Water: earth with water standing on it, turned as well (as it always was); Col_Laid:
   --  footpath already, or the stone a square's path is stepped with; Col_Zoned: a zone's ground (the
   --  zone keeps it); Col_Bare_Rock: rock, never turned (the generator bares the rock where the ground
   --  steepens and on high ground: John's "terrain too steap that it wont draw on"); Col_Standing: a
   --  boulder or a trunk (kept apart from the rock: what stands on a strip can be cleared, rock
   --  cannot); Col_Built: planks, thatch, daub; Col_No_Ground: no top of the ground within the window a
   --  stretch looks in, from 2 m over its straight line to 4 m under it; Col_Deep_Water: none, and
   --  water in that window (a channel whose bed lies deeper under the line than a stretch looks).
   type Path_Class is
     (Col_To_Lay, Col_Under_Water, Col_Laid, Col_Zoned, Col_Bare_Rock, Col_Standing, Col_Built, Col_No_Ground,
      Col_Deep_Water);
   procedure Lay_Path (From, To : Vec3; Laid : out Natural);
   --  A footpath Path_Width_M wide along the ground from From to To
   --  (metres): planned, for the band to lay (or, with the band's labour
   --  off, laid: the top of the ground turned to footpath and anything
   --  growing on it cut).  Laid: block columns of it there are to turn (0:
   --  nothing there to lay on, or refused: Path_Refusal).
   --  Paths lie straight or at 45 degrees (John, 2026-11-19: "we need to do
   --  something about the paths being at slight angles, I think we need to
   --  lock the paths to straight and 45 degree angles, slighty being off
   --  doesn't really work in a voxel world, then we can start planning
   --  structures on that design pathway, keeps things tight and simple").
   --  A line a path is planned along is made so by whoever orders it
   --  (Castle.Actions, Path_Snap), with these two; Lay_Path lays whatever
   --  line it is given, and paths laid before lie as they lay.
   --
   --  Path_Line_Start (P): where a line begun at P begins: the corner of
   --  four blocks nearest it; on a path that lies so, the corner nearest it
   --  on that path's middle line; and the end of a path within
   --  Path_Width_M of that, so that a line goes on from an end or branches
   --  from a path's middle.  Path_Line_End (From, P): where a line from
   --  From toward P ends: along the nearest of the eight ways (east, north
   --  east, north ...), a whole number of blocks along it (two at the
   --  least; pointed nearer From than Path_Line_Least_M it is From itself:
   --  no line), as near P as that comes; and where that crosses the middle
   --  line of a path within Path_Width_M of there, at the crossing: a line
   --  drawn up to a path meets it.  So a line begun on a corner of blocks
   --  ends on one, its sides fall on block edges, and it is the same number
   --  of blocks across all along (four when straight; aslant five, a step a
   --  block).  Both give back what they are given when it is such a point
   --  already (the line shown and the line ordered are one line).  The
   --  height is the ground's there.
   Path_Line_Least_M : constant := 0.5;
   function Path_Line_Start (P : Vec3) return Vec3;
   function Path_Line_End (From, P : Vec3) return Vec3;
   --  **The height of a line's point under a tree is the ground's under it** (found 2026-11-22: the
   --  walking map's first floor there is a bough, and a path whose end was given a bough's height,
   --  four metres up and more, had metres by that end that looked for their ground up there and
   --  found none: never counted, never laid.  4 of some 1,680 parts of the paths of stockyards put
   --  down whole at ten places).  Of every line planned: the path tool's, a zone's put down whole,
   --  the square's, housing's pulled with its path.
   --  Set_Line_Ground (False), --no-line-ground: the first floor's height, as it was.  Not saved.
   procedure Set_Line_Ground (On : Boolean);
   function Line_Ground return Boolean;
   --  **However high the bough** (found 2026-12-12 at a corner of a stockpile's pathway in the wood at
   --  832 964, where its walls stepped in a wider strip had put that corner under a tree: a bough six and a
   --  half metres over the ground.  The ground under a point was looked for no further than six metres down,
   --  a site's reach (Top_By), none was found, and the point kept the bough's height: the two stretches that
   --  meet at that corner had 13 metres that were never counted and never laid, 137 block columns).  The
   --  ground under it is looked for all the way down.
   --  Set_Line_Down (False), --no-line-down: no further than six metres under the bough, as before.  Not saved.
   procedure Set_Line_Down (On : Boolean);
   function Line_Down return Boolean;
   procedure Lay_Path_Through (From, To : Vec3; Laid : out Natural);
   --  A path as the player orders one (the path tool): Lay_Path, but that
   --  housing gives way under it where no hovel's lot is (John,
   --  2026-11-20, of a path pulled through housing: "should give way as
   --  built, if the path can pass and not interfere with anything built"):
   --  the block columns of housing under the path are no zone's any more,
   --  the lots still to begin are laid out anew.  Through a hovel's lot,
   --  begun or standing, it is refused; through any other zone or the
   --  lord's cart, as Lay_Path refuses it.  Pull_Gave_Way: how many block
   --  columns gave way.  Set_Path_Through (False), --no-path-through: as
   --  Lay_Path, as before.  Not saved.
   procedure Set_Path_Through (On : Boolean);
   function Path_Through return Boolean;
   --  **A road** (John, 2026-12-09: "We're going to add a road that's 2 meters wide to connect the square
   --  to faraway stockpiles"; his pages of that day: "ROAD 2m", and of two paths side by side "= 2m").  A
   --  road is two paths laid side by side, each as any path is: planned, laid by the band a stretch to a
   --  serf, what stands on it cleared, read from the ground.  Lay_Road lays the two along a middle line
   --  that runs one of the eight ways from a corner of blocks to one (the line the path tool draws:
   --  Path_Line_End): squarely each lane's own middle line Road_Lane_B blocks to either side of it, two
   --  metres of path in all; aslant one lane a block out to one side and the other two blocks out to the
   --  other (across a slanting line the corners of blocks come every 35 cm), with a row of blocks
   --  between the two strips that is laid with them (Set_Paths_Beside's rule), 1.94 m in all.  Which
   --  lane lies on which side goes by the line and not by the way it was pulled, so a road pulled on
   --  from a road's end lies on that road's line.  Begun on a path that runs its way and is no road's
   --  lane (at that path's end, or along it), the path's own line is one of its lanes and the other
   --  lies beside it, on the side it is pulled toward (Toward: the point pulled to, as it was pointed;
   --  on the line itself, the side no zone lies along, else the left of the line's own way): a road
   --  goes on from a path, and a path is made a road, without the two lying half over each other.
   --  A line that lies on no corners is laid as one path.
   --  Housing gives way under a road as under the path tool's path; through a hovel's lot, another zone
   --  or a cart it is refused whole (Path_Refusal says why), neither lane laid.
   --  Road_Lanes: the two lanes' lines of a road along From .. To (Ok: the line lies one of the eight
   --  ways on corners).  Road_Line_Start (P): where a road's middle line begun at P begins: at the end
   --  of a road within reach, the end of that road's middle line (between its two lanes' ends), else
   --  Path_Line_Start (P).  A road's lane taken away by the player (Remove_Path) takes the lane beside
   --  it with it, and the row between them is earth again.
   --  No switch of its own: it is a new order, and nothing lays a road unasked.  Nothing saved that was
   --  not: its lanes are paths.
   Road_Lane_B : constant := 2;
   procedure Road_Lanes (From, To, Toward : Vec3; A0, A1, B0, B1 : out Vec3; Ok : out Boolean);
   function Road_Line_Start (P : Vec3) return Vec3;
   procedure Lay_Road (From, To, Toward : Vec3; Laid : out Natural);
   function Roads_Laid return Natural;        --  (a measure, not saved: roads laid since the program began)
   --  Whoever lays a metre of path goes to its middle **on the ground the path lies on**: where a
   --  bough that can be stood on hangs over it (two floors in that half metre of the walking map) the
   --  floor nearest the stretch's own height, not the first.  (Gone to on the bough, the metre was
   --  never laid: no way up to it.  Found 2026-11-21 on the path round a square of eleven metres on
   --  sloping ground, a tree beside it that is not felled for it: the square's wall, which waits for
   --  its path, was left with a gap a metre wide.)  Set_Metre_Ground (False), --no-metre-ground: the
   --  first floor, as it was.  Not saved.
   procedure Set_Metre_Ground (On : Boolean);
   function Metre_Ground return Boolean;
   --  **What stands on a path is cleared by the band as the path is laid** (John, 2026-11-27: "we
   --  need to clear the obstacles that intersect with the paths", with a boulder standing on a laid
   --  path at a zone's corner and a path being laid that runs into boulders).  A path was laid only
   --  where the top of the ground is earth: a boulder, a tree or a stump on its strip was passed
   --  over and the path counted as laid, and a bush stood on the path laid under it.  Now, of every
   --  stretch's strip (its Path_Width_M, where it is no zone's):
   --    a boulder   its stone is prised off it by the band, an extra task as the laying is (after
   --                the laying: whoever has a place at the extra tasks and no metre to lay), block
   --                by block from the top and from the outside in by one who stands on the ground
   --                beside it, never a block with no open side, so that no pit is left (Source_At,
   --                Stand_Beside: the stone-fetching there always was).  Only what stands on the
   --                strip: the rest of the rock stands beside the path.  The stone goes where
   --                fetched stone goes: to the square's walls while they want any, else to the
   --                stores, and with no room there it is left lying.  A block column of rock that
   --                nothing more can be prised off and that lies in the ground (level with earth or
   --                path beside it, or with rock beside it that does) is the path's to lay: footpath
   --                at that top, nothing under the turf beside it; so the floor left where a rock
   --                is prised away from its ends inward is laid behind whoever prises, and stood on
   --                for the next of it.  Not on the square's own path, whose walls and steps are
   --                planned by the rock as it stands.
   --    a tree      whose foot is on the strip is felled and taken out, stump and roots, as a tree
   --                in a stockpile put down whole is (before the laying; an apple tree too, whatever
   --                the standing order says); and the stump of one felled before.
   --    a bush, leaves, a bough   over a block column of the strip, as far up as a serf needs under
   --                them (Castle.Nav.Head_B), are cut when that column is laid (on the square's own
   --                path too): never a cart's bed or a house's timber.  One cut takes the whole
   --                bush, including branches over the verge and its gathering record.
   --  Not cleared: a cart (a path through one is refused), a horse, a fence or a building (zoned
   --  ground is no strip's), water and rock under it, rock too high to reach from any ground (more
   --  than 1.75 m over where one can stand): that stays, and is not counted.
   --  Path_Rocks_Left, Path_Trees_Left: the stretches with stone still to prise that someone could
   --  stand by, and with a tree or a stump on them, as last read (with the stretch's metres, once a
   --  second while it has any of either): each is a reason to turn to the band's building, and
   --  keeps that stretch's ground in (Ground_Reach_M).
   --  With the band's labour off nothing is cleared.  Build_Paths_Now (--paths-built) lays as it
   --  did, clearing nothing: what it leaves standing is then the band's to clear.
   --  Set_Path_Clear (False), --no-path-clear: a path laid round what stands on it, as before.
   --  Not saved.
   procedure Set_Path_Clear (On : Boolean);
   function Path_Clear return Boolean;
   function Path_Rocks_Left return Natural;
   function Path_Trees_Left return Natural;
   procedure Build_Paths_Now (Backward : Boolean := False; Most : Natural := Natural'Last);
   --  Every stretch planned laid on the spot, as Build_Camp_Now builds the
   --  camp: for scripted starts (--paths-built) and the checks.  (Backward:
   --  the last stretch first and each stretch's last metre first: what is
   --  laid is not to depend on the order it is laid in, and the checks and
   --  colony_run --paths-backward lay it both ways to see.  Most: so many
   --  metres of them at the most, the rest left to lay: for building
   --  something else between two parts of them, colony_run --walls-between.)
   function Paths_To_Lay return Natural;   --  metres of planned path still to lay, as last counted
   function Path_Todo (K : Positive; Metre : Positive) return Boolean;
   --  Metre Metre (from its first end) of stretch K is still to lay, as last
   --  counted: for whatever shows a planned path.
   procedure For_Path_Left (K : Positive; Visit : not null access procedure (X, Y, Zr : Integer));
   --  Every block column of stretch K that is still to be turned to
   --  footpath, as its ground lies now, and the row of that column's top:
   --  for whatever shows a planned path on the ground it will lie on (John,
   --  2026-11-12: "the pathing zone also just forms a stright line by
   --  elevation and it is in the air above the ground instead of drawing
   --  along it").  West to east, and south to north in each line of columns.
   procedure For_Path_Line (From, To : Vec3; Visit : not null access procedure (X, Y, Zr : Integer));
   --  And every block column a path laid From .. To would have to turn,
   --  piece by piece as Lay_Path would record it: for the line as it is
   --  drawn.  Nothing is changed.
   procedure For_Path_Columns
     (K : Positive; Visit : not null access procedure (X, Y, Zr, Metre : Integer; Class : Path_Class));
   --  Every block column within stretch K's width, turned or not, and what it is to the path
   --  (Path_Class, by the one test the laying goes by): for whoever counts what was ordered against
   --  what was laid (colony_run --path-stats).  Zr: the row of its top (where
   --  the stretch finds no ground, the top of the ground there is within 16 m of its line, -1:
   --  none); Metre: which metre of the stretch, from its first end.  A column at a joint of two
   --  stretches is within the width of both.  Nothing is changed.
   procedure Path_Ends (K : Positive; A, B : out Vec3);     --  stretch K's two ends
   --
   --  **What of a line will not be laid, said before it is ordered** (2026-11-27; John: "as well as
   --  preventing the player from pulling paths path terrain too steap that it wont draw on").  A
   --  line was planned whole and the band then left out, with nothing said, every block column
   --  whose top is bare rock, a boulder or a trunk, or whose ground lies out of the window its
   --  stretch looks in.  Path_Stops (Class): a column of that class is never turned to footpath (a
   --  boulder or a trunk stops a path only while the band does not clear them off a strip).
   --  For_Line_Columns: every block column within the width of a line From .. To, piece by piece
   --  as Lay_Path would record it, each once (a column at a joint by the piece it lies along),
   --  with its class and the metre of the whole line it is in; a piece on ground that is not held
   --  is not visited (it is taken on trust, as Lay_Path takes it).  Path_Line_Survey: the line's
   --  metres, how many of them will have nothing laid (fewer than Path_Metre_Least of a metre's
   --  block columns can be turned, are path already or are a zone's), the first of those and what
   --  stops it there (the stopping column of that metre nearest the middle line, the first along
   --  it).  Path_Stop_Said: "bare rock".  They read; nothing is changed.
   Path_Metre_Least : constant := 1;
   --  (a first value, his to tune: a metre with one block column that can be laid counts as laid;
   --  a straight path has sixteen block columns in a metre, one aslant about twenty-three)
   type Path_Stop is
     (Not_Stopped, By_Rock, By_Standing, By_Built, By_Window, By_Water,
      By_Zone, By_Lot, By_Cart, By_No_More, By_Laid);      --  (and what Lay_Path refuses a whole line for)
   function Path_Stops (Class : Path_Class) return Boolean;
   procedure For_Line_Columns
     (From, To : Vec3; Visit : not null access procedure (X, Y, Zr, Metre : Integer; Class : Path_Class));
   type Line_Survey is record
      Metres       : Natural := 0;             --  whole metres of the line
      Unlaid       : Natural := 0;             --  those with nothing that will be laid
      First_Unlaid : Natural := 0;             --  the first of them from From (0: none)
      Why          : Path_Stop := Not_Stopped; --  what stops the first of them
   end record;
   function Path_Line_Survey (From, To : Vec3) return Line_Survey;
   function Path_Stop_Said (S : Path_Stop) return String;
   --
   --  **A pull is stopped where a path cannot be laid** (2026-11-27, the same words of his;
   --  Castle.Actions.Path_Cut).  Path_Line_Reach (From, To), of a line that lies one of the eight
   --  ways (as Path_Line_End makes it): the furthest end short of To, a whole number of blocks
   --  along that way, that the line can be laid to, and what stops it there, together.  It can be
   --  laid to an end when every metre of the line to it has something laid (Path_Line_Survey: the
   --  first metre with nothing stops it) and Lay_Path would not refuse the line whole: no zone and
   --  no cart on its middle line (housing with no hovel's lot on it gives way to the path tool's
   --  line, Lay_Path_Through, and is no stop), something to lay on it read as one stretch, room
   --  among the paths.  The end it gives is one Path_Line_End gives back (a crossing within a
   --  metre draws an end to itself: such an end is stepped back from), so given its own end it
   --  gives that end, not stopped: the line shown and the line ordered are one line.  To = From:
   --  none of it can be laid.  It reads; nothing is changed.  Path_Stop_Words: what is said of a
   --  stop, of a line stopped short ("bare rock ahead: a path is laid on earth") and of one none
   --  of which can be laid ("bare rock here: a path is laid on earth, begin it beyond the rock").
   --  Path_Not_Laid: the order's refusal when none of it can be (Path_Refusal says those words).
   type Line_Reach is record
      To    : Vec3 := (0.0, 0.0, 0.0);         --  the end the line can be laid to
      Asked : Vec3 := (0.0, 0.0, 0.0);         --  the end as it was asked
      Stop  : Path_Stop := Not_Stopped;        --  what stops it short of that
   end record;
   function Path_Line_Reach (From, To : Vec3) return Line_Reach;
   function Path_Stop_Words (S : Path_Stop; None_Laid : Boolean) return String;
   procedure Path_Not_Laid (S : Path_Stop);
   function Paths_Left_Key return Natural;
   --  Moves when what is still to lay does (a stretch planned, a metre
   --  laid, a stretch read from the ground again).
   function Stretch_Of (I : Positive) return Natural;   --  the stretch member I has to lay (0: none)
   function Laid_By (I : Positive) return Natural;      --  metres it has laid since it was given one
   procedure Set_Path_Holes (On : Boolean);
   --  On (the default): a hole in the ground under a metre of path is
   --  filled as the metre is laid, to the ground round it, and the path
   --  laid over it (John, 2026-11-13: "It would be nice if there was a way
   --  for serfs to fill in holes in the path when they are compacting the
   --  ground").  A hole is a column with nothing of the eight round it
   --  lower and more than half of them higher: a pit, a dent, a ditch a
   --  block wide; never a step of a slope, which a path goes down as it
   --  did.  The earth is the turf cut where the path is laid.  Off: a path
   --  goes down into a hole as it did.  Saved with the colony.
   function Path_Holes return Boolean;
   procedure Set_Path_Level (On : Boolean);
   --  On (the default): a metre of path is levelled as it is laid (John,
   --  2026-11-17: "paths still need to be leveled as well to elimiate small
   --  bumps and holes in the road, some holes get filled, others don't").
   --  The path has a line of its own: at each quarter metre along it the
   --  middle height of the ground across its width, and that smoothed over
   --  Path_Level_Span_B before and behind, so that a slope keeps its steps
   --  and a bump or a dent shorter than the span is gone.  Each column laid
   --  is cut down or filled up to that line where it is within Path_Level_B
   --  of it: across its width the path lies level, and along it it steps
   --  only where the land does.  Further off than that it is a bank or a
   --  ditch, and the path goes over it as it did.  Off (--no-path-level):
   --  only closed hollows are filled, as before.  Saved with the colony.
   function Path_Level return Boolean;
   --  A forester set to building (John, 2026-11-19: "serfs fill jobs as the
   --  have been, as the are needed, dictated by skill. We can assign jobs in
   --  the development, AI so keep adding new jobs as we work them in to that
   --  list, but the player won't need to delegate further, past opening
   --  positions").  A builder is still the forester best at building with no
   --  house to build; one set so here takes a house before any that is not,
   --  whatever their skill, and fells when there is none.  It sets the job
   --  to forester; giving any job lifts it.  For development: the game
   --  offers it on a person's menu (--no-dev-jobs: not).  Saved (blob 32).
   procedure Strike_Down (I : Positive);
   --  For the checks, as Supply is: member I dies where it stands.
   procedure Set_Builder (I : Positive; On : Boolean);
   function Is_Builder (I : Positive) return Boolean;
   --  The stockman and the carpenter named by hand, for development as the
   --  builder is (John, 2026-11-22, asked whether the cook, the stockman and
   --  the carpenter should be on that list: "yes add the cook and the
   --  stockman and carpenter"; the game offers them on a person's menu,
   --  --no-dev-jobs: not).  Name_Stockman makes member I a porter and the
   --  storehouse's stockman whatever its portering; Name_Carpenter a
   --  forester and its carpenter whatever its carpentry (one with a house to
   --  build leaves it to another builder).  **Before the storehouse stands**
   --  the one named is a porter or a forester like any other, and is its
   --  stockman or its carpenter from the moment it stands (a carpenter-to-be
   --  that took a house to build meanwhile leaves it then).  It is so for as
   --  long as it lives and keeps that job: given other work, the next is
   --  chosen by skill, as ever.  With the rule off (Set_Stockman (False),
   --  Set_Carpenter (False)) the name is kept and nobody is.  Nothing new is
   --  saved: who the stockman and the carpenter are always was.
   procedure Name_Stockman (I : Positive; By : Actor := The_Player);
   procedure Name_Carpenter (I : Positive; By : Actor := The_Player);
   --  **The stockhands** (John, 2026-11-28: "there are two stockhands that help the stockman at the
   --  storehouse ... and use the carts to transfer resources from the stockpiles to the storehouse";
   --  "Stockpiles can be marked for removal ... the stockhand will prioritize transportation of
   --  resources from that stockpile").  Once the storehouse stands, up to Max_Hands of the porters
   --  that are not its stockman are its stockhands, the best at portering first (Choose_Hands, once
   --  a colony second; one stays a stockhand while it lives and is a porter).  A stockhand, with its
   --  hands empty, before a porter's work: a load out of a stockpile the player has ordered
   --  removed, to the stockyard's staging.  Then a porter's work, whatever the colony is short of
   --  (it is a porter still: with every porter the storehouse's, somebody draws the water).  And
   --  with nothing of that to fetch: the stockman's sorting, off the staging to where a thing
   --  belongs (it puts things where the stockman may); then a load out of whichever stockpile's
   --  place is nearest it, to the staging, while a staging place has room for it (Go_Haul; never a
   --  whole deer).  So what the band leaves on a stockpile comes to the stockyard.  On foot: its horse and cart are the next
   --  piece.  Name_Stockhand: member I a porter and a stockhand, by hand, for development (the last
   --  named takes the second's place where both are had; the stockman so named is stockman no
   --  more).  Set_Stockhands (False), --no-stockhands: none, as before.  Saved (blob 58: the switch
   --  and who they are).  First values of mine: the order of its work, a load by hand as any
   --  porter's.
   Max_Hands : constant := 2;
   procedure Set_Stockhands (On : Boolean);
   function Stockhands return Boolean;
   function Stockhand (K : Positive) return Natural;       --  the K-th (0: none; none until the storehouse stands)
   procedure Name_Stockhand (I : Positive; By : Actor := The_Player);
   function Stockhand_Named (I : Positive) return Boolean;
   function Hauled return Natural;      --  loads a stockhand has set out with from a stockpile for the staging (a
                                        --  measure, not saved)
   --  **A stockhand's cart** (the same words of his: "use the carts to transfer resources from the
   --  stockpiles to the storehouse", "stockhands unload their carts in the staging area too"; and
   --  "they need a horse and a cart each, so all the conditions that makes that efficient need to be
   --  accounted for").  A stockhand with its hands empty takes a cart out where a cart is worth it:
   --  Haul_Cart_Least loads or more of a serf's lie on a stockpile put down whole (or the one
   --  ordered removed, where that is asked), the stockyard was put down whole and has places on its
   --  staging, a cart stands in the stable's yard with nothing in tow (the kit cart before the
   --  lord's, the lord's only once its salt is out of it), a horse is out in the pen, it is not hungry
   --  (2026-11-30: hungry it would load nothing at the stockpile), and it is
   --  between the band's waking and three hours before its bed hour.  It fetches the horse, backs it
   --  into the shafts as a cart is fetched for the stable (legs 21 to 24), and leads horse and cart
   --  to the path beside the stockpile, at the middle of its front (legs 31, 32; where another
   --  stockhand's cart holds that place, Stand_Step_M along the front where the front is long enough,
   --  else that stockpile is not gone to).  There the cart
   --  stands in its horse's shafts while it carries loads from the stockpile's places to the cart, the
   --  nearest first, Cart_Loads of them at the most (leg 33); then to the path before the stockyard's
   --  staging (34, 35), where it carries them from the cart to the staging's places (36), waiting
   --  where none has room (Haul_Wait_S, and not when hungry or within the hour of its bed hour); then,
   --  with another cart's worth lying on a stockpile and the day not far
   --  gone, out again, else home: horse and cart to the cart's place in the stable's yard, the horse
   --  out of its shafts and to its place in the pen, as ever (25 to 29).  A cart that comes home
   --  with a load in it (no room on the staging for it while it could wait) is taken straight to the
   --  staging by the next trip.  Fewer loads than a cart is worth are carried by hand, as before.
   --  What is on a cart is in no place and in no hands: the colony's counts of its stores do not
   --  have it until it is put down.  Set_Haul_Carts (False), --no-haul-carts: by hand alone.  Saved
   --  (blob 59: the switch, what each cart holds, what each train is at).  First values of mine:
   --  the four, the hours.  (The eight loads were his from 2026-11-29, "8 loads per cat sounds
   --  reasonable", to 2026-12-09.)
   --
   --  **A cart takes sixteen loads** (John, 2026-12-09: "The cart will take 16 loads at a time. I don't
   --  know what it's at now, but whatever it is, we need to increase it to 16").  Of a cart loaded at a
   --  stockpile and of one loaded at the stockyard for a hovel alike (Step_Cart_Trip's Haul_Load is the
   --  one place a load is put on a cart).  Set_Cart_Sixteen (False), --no-cart-sixteen: eight, as
   --  before.  Not saved: what a cart holds is (a byte for its loads, two for each kind), and a cart
   --  loaded past eight when the rule is put off goes on with what it has.
   Cart_Loads_Was  : constant := 8;
   Cart_Loads_Now  : constant := 16;
   function Cart_Loads return Positive;
   procedure Set_Cart_Sixteen (On : Boolean);
   function Cart_Sixteen return Boolean;
   Haul_Cart_Least : constant := 4;
   Haul_Wait_S     : constant := 600.0;     --  colony seconds a cart waits at the staging for room (ten hours of the
                                            --  game's clock), while its leader is not hungry or near its bed hour
   Stand_Step_M    : constant := 6.5;       --  between two carts' places before one zone's front (a cart, its horse
                                            --  and its leader, and room to turn about)
   Turn_About_S    : constant := 6.0;       --  colony seconds a stockhand's horse and cart take to be turned about
                                            --  where they stand
   Turn_Back_M     : constant := 8.0;       --  how far along a way it is looked at for turning back past horse
                                            --  and cart (Step_Cart_Trip's Leave_For)
   procedure Set_Haul_Carts (On : Boolean);
   function Haul_Carts return Boolean;
   function Cart_Trips return Natural;          --  trips a stockhand has set out on with a cart (a measure, not saved)
   function Cart_Hauled return Natural;         --  loads put on a cart at a stockpile (likewise)
   function Cart_Most return Natural;           --  the most loads a cart has held at once (likewise)
   --  **Clear of the pen** (his answer of 2026-11-29 to what he might take for a fault: "Yes I take those all
   --  as faults that need fixed"; of them, the kit cart drawn into the stable's pen on its way out of the yard,
   --  and turned about there).  A stockhand's horse is backed into the cart's shafts only a way whose ground,
   --  every quarter metre from the end of its bed to where its leader stands as the horse is backed in, is
   --  ground a cart goes over within two blocks of the last (a step its leader climbs), none of it (nor a
   --  horse's breadth either side) the stable's pen or building.  The ground had been looked at every two
   --  thirds of a metre from 1.66 m to 6.28 m, which stepped over the pen's fence from the yard's lane nearer
   --  it, and ran past the end of the yard from its other lane's far place (where the horse and its leader
   --  stand within it).  A cart that cannot be taken out so is let be ten hours of the game's clock (600 colony seconds) and the other taken
   --  (a memo a cart); a cart come home is set down where its place is, or near, out of the pen and the
   --  building.  Set_Clear_Of_Pen (False), --no-clear-of-pen: as before.  Saved (blob 60).
   procedure Set_Clear_Of_Pen (On : Boolean);
   function Clear_Of_Pen return Boolean;
   function Tow_In_Pen return Float;
   function Tow_S return Float;
   function Tow_On_Path_S return Float;
   --  (measures, not saved: colony seconds a cart has been in tow after the arrival since the program began, and
   --  of them those its middle lay on a path's own ground: Set_Cart_Roads)
   --  (a measure, not saved: colony seconds a cart in tow after the arrival has stood in a stable's pen or
   --  building since the program began)
   --  **A cart's own way** (the same answer of his; of the faults put to him, "the horse walks round the cart
   --  when they turn about on the spot", and a cart in tow swinging 59 degrees in a step).  A stockhand's
   --  horse and cart go out of the stable's yard, from place to place and home to it, and a cart drawn to the
   --  stable from where it stands goes to the path before its yard, by a way found for a horse and cart
   --  (Cart_Way): from where its leader stands, the way it faces, never turning sharper than a
   --  circle of Way_Turn_R_M nor back on itself, over ground a cart goes over Way_Side_M either side of its
   --  middle and no zone's but a stable's yard, and come to the metre behind a place facing along it: where
   --  it would turn back, it goes on to where there is room and round, or on round by the paths.  Its leader
   --  walks it as it is found (it is not found again on the way).  Where none is found, its leader's own way
   --  and the turn about where it stands, as before (counted: Turned_On_Spot, No_Cart_Way).  A train come to
   --  the metre behind its place from before it goes on straight to it, the place's way turned about.
   --  Set_Cart_Ways (False), --no-cart-ways: its leader's own way and turned about where it stands, as before.
   --  Saved (blob 60).  First values of mine: the 1.25 m circle, the quarter metre either side.
   Way_Turn_R_M   : constant := 1.25;      --  the tightest circle a horse and cart are led round, metres
   Way_Side_M     : constant := 0.25;      --  ground a cart goes over, this far either side of its middle
   Way_Step_M     : constant := 0.5;       --  the search's step, straight on or round
   Way_Cell_M     : constant := 0.5;       --  where its leader may be, by cells of this size
   Way_Faces      : constant := 16;        --  and the way it faces, by sixteenths of a turn
   Way_Near_M     : constant := 0.75;      --  a way ends this near where it goes (then on straight to it)
   Way_Facing_Rad : constant := 0.61;      --  facing within this of the way asked for there (35 degrees)
   Way_Margin_M   : constant := 15.0;      --  the ground searched: the box of the two ends and this round it
   Way_Nodes      : constant := 40_000;    --  places tried at the most
   Way_Cells_Most : constant := 320;       --  a box of more cells along a side is not searched (160 m)
   --  Probe a loaded route using the same turn, wheel and clearance
   --  tests as a working train. The route follows its leader.
   --  Last_On_Foot allows a house delivery to stop at a wide paved
   --  landing. Ordinary probes and hauls must still reach the goal.
   --  Camp_Team excludes the draft and its bed from the additional
   --  check of unzoned freight and tethered horses at camp.
   Door_Walk_M : constant := 40.0;
   procedure Cart_Way (From, Facing, To, To_Facing : Vec3; R : in out Castle.Nav.Route; Found : out Boolean;
                       Last_On_Foot : Boolean := False; Camp_Team : Natural := 0);
   procedure Set_Cart_Ways (On : Boolean);
   function Cart_Ways return Boolean;
   --  A stockhand needs a route for both wheels before collecting a
   --  horse. The comparison switch restores the old narrow search.
   procedure Set_Cart_Tracks (On : Boolean);
   function Cart_Tracks return Boolean;
   --  **A cart keeps to a road** (2026-12-09; mine, with his road of that day: "a road that's 2 meters wide to
   --  connect the square to faraway stockpiles").  A way of a cart's own was the shortest a cart can take: with
   --  a road laid out to a far stockpile the stockhand led horse and cart along it or just beside it, as the
   --  search's cells fell (on the road for 34 to 45 of some 63 seconds a leg, up to a metre off it).  Now the
   --  search tries first, of the places as far along, the one that is on a path's own ground: each place is
   --  reckoned Road_Pull_K times as much further as it lies off a road (nought with the whole of the bed's
   --  breadth on path; the nearest path's ground looked for Road_Reach_M round it; not beside a stable:
   --  By_Stable).  So a cart keeps to a road that runs its way.  **What it costs**: the way found is the
   --  shortest no more.  A place the search has come to by the road is not looked at again by a shorter way
   --  over the grass, and a cart goes round by a path where it cut across: on the layout the road was first
   --  tried on, a trip to the stockpile by the square was 78 s in tow where it was 59, and in each of three
   --  pairs of runs of 41 days fewer trips were begun with the rule than without (9 for 13, 10 for 12, 4
   --  for 6; the loads 121 for 150, 133 for 135, 33 for 41).  Nobody goes faster for it.
   --  Set_Cart_Roads (False), --no-cart-roads: a way chosen by its length alone, as before.  Saved with the
   --  colony since blob 70 (a way found after a load is found as one before it was); Reset leaves it as the
   --  program has it.  Mine, with his road; first values of mine.
   Road_Pull_K     : constant := 1.0;
   Road_Reach_M    : constant := 3.0;
   Road_Field_Cost : constant := 1.0;  --  extra cost per metre pulled over rough ground
   procedure Set_Cart_Roads (On : Boolean);
   function Cart_Roads return Boolean;
   --  **A horse backed into a cart's shafts, and its leader, stand on the ground before them** (a fault
   --  mended on 2026-12-12; his "Serfs in the air is a fault").  As a stockhand's horse was backed into the
   --  shafts of a cart, it and its leader were put before the cart on the cart's own level: on a slope
   --  that is under the ground uphill of the cart and in the air downhill.  The cart's own way was then
   --  searched from that height, and where the ground stood more than two blocks over it no first step
   --  could be taken: "none found" (once in the 41 days of tools/road.sh's game, at a cart set down with
   --  its shafts up a slope of five blocks in four and a half metres, once the path before a door was cut
   --  to one row and the game took another course; found by that script, 2026-12-12).  Now each is put on
   --  the ground's top where it comes to stand, looked for from the cart's level.
   --  Set_Shafts_Ground (False), --no-shafts-ground: on the cart's own level, as before.  Not saved.
   procedure Set_Shafts_Ground (On : Boolean);
   function Shafts_Ground return Boolean;
   --  **Eight ways for a cart's shafts** (the same answer of his; of the faults put to him, "beside the 45
   --  degree square the lord's cart never gets into the stable", as on `main`).  A cart to be drawn by a horse
   --  (into the stable, or out of its yard by a stockhand) has its shafts turned one of the four ways along the
   --  grid where there is room before it for the horse and its leader (Go_Stable_Cart), else one of the four an
   --  eighth of a turn off them (of a stockhand's cart standing aslant, the four along the grid).  Set_Eight_Ways
   --  (False), --no-eight-ways: the four alone, as before.  Saved (blob 60).
   procedure Set_Eight_Ways (On : Boolean);
   function Eight_Ways return Boolean;
   --  **A cart's bed and its horse clear** (the same answer of his; of the faults put to him, the kit cart
   --  drawn into the stable's pen).  A cart in tow goes where its leader went, its middle Cart_Back_M behind,
   --  its bed pointing at the way 1.4 m on: round a turn its back swings out as much as a metre past the way,
   --  and its front in; its horse likewise, less.  A way of a cart's own was looked at a quarter metre either
   --  side of where its leader goes, and the two carts' first way into the played game's stable took a bed
   --  half a metre over the corner of its building, and others a bed or a horse over the pen's fence, up to
   --  three quarters of a metre.  Now each place the search tries is looked at where the cart's bed and its
   --  horse would then lie (Bed_Half_L_M by Bed_Half_W_M, Horse_Half_L_M by Horse_Half_W_M, as Step_Trains
   --  puts them behind their leader), none of it a stable's pen or building; while bed or horse are still on
   --  the way they came by, they lie where they are, and are not looked at.
   --  Set_Bed_Clear (False), --no-bed-clear: the quarter metre either side of its leader alone, as before.
   --  Saved (blob 61: 60 is as 5f6e002 saved it, whose build was his for two hours).  First values of mine: the
   --  bed and the horse as they are drawn.
   Bed_Half_L_M   : constant := 0.95;      --  a cart's bed: half its length, and half its breadth
   Bed_Half_W_M   : constant := 0.45;
   Horse_Half_L_M : constant := 0.75;      --  a horse in a cart's shafts, likewise
   Horse_Half_W_M : constant := 0.25;
   procedure Set_Bed_Clear (On : Boolean);
   --  --earth-loads replays the old basket and stockpile rules. This
   --  comparison setting must also be given when loading such a run.
   procedure Set_Earth_Loads (On : Boolean);
   function Earth_Loads return Boolean;

   --  With --earth-loads only.
   --  **Earth for a hollow is tipped before its carrier leaves off** (2026-12-09; found on the square of
   --  fifteen metres, whose floor has more to fill: at the tests' square at 45 degrees three of the band
   --  stood a week with earth in their hands, starving, a few metres from the hollow it was for).  Whoever
   --  is very hungry with food to be had, or due in bed, leaves off what it is doing at once; a load in
   --  its arms it takes where it was going first, and for earth that is a hollow of the camp's floor; and
   --  on its way there it was very hungry still, and left off again, every step of the clock, without
   --  taking one of its own.  A load of stone for the square's wall and one for the stable were let by
   --  for that reason long since ("left off, it would be taken up again the same moment, all night"); so
   --  now is earth on its way to a hollow: it is tipped there, and then its carrier eats.
   --  Set_Floor_Load (False), --no-floor-load: as before.  Not saved.
   procedure Set_Floor_Load (On : Boolean);
   function Floor_Load return Boolean;
   --  **Nobody shut in by a cart set down** (2026-12-06; found when the day's two rules moved who stood
   --  where: in the tests' colony on a square at 45 degrees a hunter stood in the stable's yard, a metre
   --  under the land beside it, when a cart's bed was set down along the yard's edge; the bed stands three
   --  rows over the ground and the bank four, the walking map climbs two, and the half metre between the
   --  two was all the ground she had: she starved there, 22 hourly lines of it in two and a half days).
   --  A bed is real blocks, so whoever it closes in is closed in for good.  At the colony's next step
   --  after a bed is laid, whoever is within Bed_Free_M of its middle and has no way to the stake from
   --  where it is (the plan finds none, its search not cut short) is stood on the nearest ground that
   --  has one.  As a house's ground, a levelled stable and a stable that stands already do for whoever
   --  they close over (Stand_On_Fill, Stand_On_Level, Stable_Stands).
   --  Set_Bed_Free (False), --no-bed-free: as before.  Not saved.  Bed_Freed: how many it has moved.
   Bed_Free_M : constant := 4.0;
   procedure Set_Bed_Free (On : Boolean);
   function Bed_Free return Boolean;
   function Bed_Freed return Natural;
   function Bed_Clear return Boolean;
   function Bed_In_Pen return Float;
   --  (a measure, not saved: colony seconds the bed or the horse of a cart in tow after the arrival has lain
   --  over a stable's pen or building since the program began; Tow_In_Pen counts the cart's middle alone)
   --  **Turned about at the end of the path** (his words of 2026-11-29, evening, of a cart come to a hovel's
   --  door on a housing path that ends: "just have the cart turn around at the end of the path, don't change how
   --  the housing is laid out just to make a place to turn the horse cart around").  Where no way of a cart's
   --  own is found from where horse and cart stand to where they go next, horse and cart go on, the way they
   --  face, to the end of the path they stand on (Path_End_Ahead) and come back to two metres short of it facing
   --  back, by a way of a cart's own, turning about where the ground there lets them (past the path's end); on
   --  no path's line, round to where they stand, facing back; then on from there (leg 38).  None found so: as
   --  before, the turn about where they stand.  Set_End_Turns (False), --no-end-turns: as before.  Saved
   --  (blob 62).
   procedure Set_End_Turns (On : Boolean);
   function End_Turns return Boolean;
   function End_Turns_Made return Natural;   --  (a measure, not saved)
   --  **Turned about by hand** (his words of 2026-11-30, on the turn at the end of the path: "just have then
   --  unhook the cart and the horse and just turn them around").  Where no way of a cart's own is found from
   --  where horse and cart stand to where they go next, and the way there is the shorter from before the cart
   --  turned about, they are turned about where they stand, the horse out of the shafts: its leader takes the
   --  horse out of them (Unhitch_S; leg 45), leads it on out of them Lead_Out_M, round, and back past the cart
   --  Hand_Pass_M to its side, to stand behind it facing back (46); goes back past horse and cart to the end of
   --  the shafts (47) and swings the cart round by them, walking round with them Hand_Swing_M from its middle,
   --  about a point to the side, the nearest of Hand_Offs that has room (48); goes round the horse to its head (49), backs it into the shafts
   --  (Back_In_S) and puts it to (Unhitch_S; 50); then on, by a way of a cart's own where one is found, else by
   --  its own.  So too where its leader's own way turns back on itself (where horse and cart were turned about
   --  where they stood).  All of it on the side of the cart where there is room (ground a horse and its leader
   --  walk on along their ways; at every fifteen degrees of its swing, ground no more than half a metre over
   --  the cart's own under its bed and nothing over that, and nothing standing on the ground under its shafts,
   --  which rest on it or are held over it); where neither side has it, on along the path they stand on, the way
   --  they face, by a way of a cart's own to the first place within Room_Ahead_M (every metre) where a cart
   --  standing along the path has it, and by hand there (leg 39); none: as before, the turn at the end of the
   --  path, else the turn about where they stand.  (Drawn: the shafts of a cart let down resting on the ground
   --  under their ends, and held at its leader's hands' height over it while it swings the cart round.)  Where the way on is the shorter as they face, no turn: on by its leader's own way, as before
   --  with the turn at the end of the path off (with it on they turned about there all the same).
   --  Set_Hand_Turns (False), --no-hand-turns: as before.  Saved (blob 63: the switch, and the side each train
   --  turns on).  First values of mine: the seconds and metres below.
   Unhitch_S    : constant := 3.0;       --  colony seconds to take a horse out of a cart's shafts, or put it to
   Lead_Out_M   : constant := 1.2;       --  the horse led on out of its shafts so far before it is led round
   Hand_Pass_M  : constant := 1.3;       --  its way back past the cart, so far to the side of the cart's middle line
   Hand_Swing_M : constant := 2.6;       --  its leader walks round with the end of the shafts so far from the
                                         --  cart's middle (the shafts' bar is 2.2 m from it),
   Room_Ahead_M : constant := 12;        --  metres on along the path looked at for room to turn by hand
   type Hand_Off_List is array (1 .. 3) of Float;
   Hand_Offs    : constant Hand_Off_List := [0.4, 0.7, 1.0];
                                         --  about a point so far to the turn's side of its middle, so that the
                                         --  bed's end keeps off the other side (the cart comes to stand twice as far
                                         --  over: before a hovel's door its eave can be three quarters of a metre
                                         --  from the cart's middle line, and takes the third)
   procedure Set_Hand_Turns (On : Boolean);
   function Hand_Turns return Boolean;
   function Hand_Turns_Made return Natural;   --  (measures, not saved: turns about by hand begun, turns about
   function Hand_No_Room return Natural;      --  that found no room for one, and colony seconds a cart swung by
   function Hand_Over return Float;           --  hand had its bed or its shafts over ground a cart does not go over,
   function Hand_Room_Ahead_Made return Natural;  --  and times drawn on along the path to where there was room)
   --  Otherwise possible turns declined for a stone ring or a store.
   function Hand_Fires return Natural;
   function Hand_Stocks return Natural;
   --  **Drawn on again** (found 2026-12-01, measuring his "hunger buffer": in tools/deliveries.sh's run with it, a
   --  cart drawn on two metres to a place found to have room came to stand 0.57 m further on, where there was
   --  none, and was taken on to the end of the path and turned about there, as before the turn by hand).  Where a
   --  cart drawn on to room for a turn by hand finds none where it comes to stand, it is drawn on again from there,
   --  the same way (once more for each place found and not had; never past the path's end and two metres).
   --  Set_Room_Again (False), --no-room-again: the turn at the end of the path, as before.  Not saved.
   procedure Set_Room_Again (On : Boolean);
   function Room_Again return Boolean;
   --  **Taking goods out: a stockhand's cart delivers to a hovel being built** (his design of 2026-11-28, its
   --  fifth step: "one of the stockhands will use a cart to load and deliver resources to build sites from the
   --  stockyard"; his "Go" of 2026-11-29 to the three ways put to him; that evening, of where a cart turns at a
   --  hovel on a housing path that ends: the turn about at the end of the path, above).  Once the storehouse
   --  stands, its first stockhand, not hungry (hungry it would load nothing there), before collecting from the
   --  stockpiles, takes a cart to the stockyard's place and loads it from the stockyard's places with what a
   --  hovel being built is short of (wood, straw, stone: no
   --  more of each than it still takes and building may take, Free_For_Building), of the hovels short of
   --  Deliver_Least loads or more of what the stockyard holds the one nearest the stockyard's place; draws it to
   --  the path before the hovel's door and carries the loads to its door, where they are its site's as a
   --  builder's are (Bring_To_House); then back to the stockyard for another, or for a load off a stockpile, or
   --  home; what the hovel no longer takes goes back to the staging.  A second stockhand delivers nothing.
   --  What is on a cart for a hovel is counted with what it has got (House_Short), so that its builder
   --  fetches none of it.  Set_Deliveries (False), --no-deliveries: none, as before.  Saved (blob 62).  First
   --  value of mine: four loads before a cart goes.
   Deliver_Least : constant := 4;
   procedure Set_Deliveries (On : Boolean);
   function Deliveries return Boolean;
   --  **Local construction first** (his words of 2026-12-09: "when a load's being brought back from the
   --  stockyard or from the lumber yard, so the serfs coming back from the lumber yard, they will deliver the
   --  load that they have to local construction first to meet the needs of local construction, and then
   --  deposit the surplus at the stockyard.  And if there's no demand for delivery then to a construction
   --  site, then it will get delivered to the stockyard"; his document since 0.17, the supply chain's sixth
   --  step, whose actor is the stock hands: "A load brought back from a camp goes first to local construction
   --  that needs it; the surplus, and all of it when no site asks, is put down at the stockyard").  A
   --  stockhand's cart loaded at a stockpile designated for a purpose (a lumber yard: a camp) goes first to
   --  the hovel being built nearest the cart that is short of something on it (wood, straw, stone:
   --  House_Short), no other cart's, and puts down there what it takes, as a delivery from the stockyard puts
   --  its loads down (Deliver_Unload); the rest goes on to the staging, as before; with no such hovel, all of
   --  it.  Mine: any hovel being built is local construction (in the played layout every lot lies past the
   --  staging as seen from the yard), one a trip; a load carried on foot is not this (the document's actor
   --  is the stock hands).  Set_Local_First (False), --no-local-first: all of it to the staging, as before.
   --  Not saved (a trip turned so is saved as a delivery is).
   procedure Set_Local_First (On : Boolean);
   function Local_First return Boolean;
   function Local_Firsts return Natural;      --  (a measure, not saved: trips from a camp that turned to a hovel)
   --  **A door's drop on its landing** (a fault found on 2026-12-11: a late line's last hovel waited six days
   --  for its straw with 85 in the stores).  Where loads are put down before a hovel's door (a block out from
   --  its front wall, on its landing) was the walking map's highest floor there; a log of the hovel's frame
   --  standing in the next block column, in the same half metre, has a floor on it three metres up, and
   --  neither a cart's unloading nor a stockman's carry found a way to it: the load went back to the staging,
   --  and the builder, waiting for the cart that kept coming, waited day after day.  Where the walking map has
   --  more than one floor there, the drop is at the one nearest the landing's level (the idiom of the
   --  conventions' 2026-11-22: the floor nearest a height known to be the ground's); with one floor, as
   --  before.  Set_Drop_Floor (False), --no-drop-floor: the highest floor, as before.  Not saved.
   procedure Set_Drop_Floor (On : Boolean);
   function Drop_Floor return Boolean;
   --  **Nobody stands in the air** (2026-12-12; John, of the count of those standing at a stockpile's cut
   --  with nothing under them: "Serfs in the air is a fault").  A cell of the walking map is four block
   --  columns, half a metre square, and has a floor where two of them stand on ground: the other two may be
   --  a hole of any depth, "stepped over".  One who stops in such a cell over a column that is the hole
   --  stands with nothing under its feet (the drawn figure stands on its own column's ground where that is
   --  within a metre, at the foot of the bank it is on, and in the air where it is deeper).  At the end of
   --  the step of one that did not move in it, out of doors, not leading a horse or a cart nor being led in,
   --  not at a ladder or a roof, with no ground in the three rows under its feet in its own block column: it
   --  is stood on the middle of the nearest of the eight block columns round its own that bears it (ground
   --  in the row under its feet, a serf's height of room over it, in a cell with a floor at that row, not
   --  round a wall's corner): half a metre aside at the most, at the same height.  With none it is let be.
   --  Of those standing only: one walking along a rim still passes over the hole's corner.
   --  Set_Feet_Down (False), --no-feet-down: left where it stopped, as before.  Not saved.
   procedure Set_Feet_Down (On : Boolean);
   function Feet_Down_Rule return Boolean;
   function Feet_Stood_Down return Natural;    --  (a measure, not saved: how often one was stood so)
   function Door_Handoffs return Natural;     --  carts parked short for a final walk, not saved
   function Door_Drops_Failed return Natural;  --  (a measure, not saved: a cart's unloadings and a stockman's carries
                                               --  to a hovel's door that found no way to its drop)
   function Drop_At (K : Positive) return Vec3;   --  where loads for house K are put down (K in 1 .. House_Count)
   function Deliver_Trips return Natural;      --  (measures, not saved: trips set out on to deliver, and loads
   function Delivered return Natural;          --  put down at a hovel's door)
   --  (The builders there helping to unload a cart at a hovel's door, his "Builders can help unload at the sites" of
   --  2026-11-28, was built on 2026-12-01 (blob 66), put off that afternoon on his words ("let's make this simple,
   --  don't have the builders help unload, it was a nice idea, it's impracticle") and taken out of the code on his
   --  "just remove it" of 2026-12-04: the stockhand unloads alone.  A save of blobs 66 to 68 with a builder at it
   --  loads with that builder idle, what it holds for the staging: Load.  The code: git, ffa1970.)
   function Cart_Ways_Found return Natural;   --  (measures, not saved: legs a horse and cart went by a way of
   function No_Cart_Way return Natural;       --  a cart's own, legs none was found for, times turned about where
   function Turned_On_Spot return Natural;    --  they stood, and times come to a place from before it)
   function Stood_Flipped return Natural;
   function Stockman_Named (I : Positive) return Boolean;
   function Carpenter_Named (I : Positive) return Boolean;
   --  Member I is the stockman (the carpenter), or is the one named to be
   --  when the storehouse stands: for a menu's mark.
   --  How a house begun from now on is made (John's notes of 2026-11-17;
   --  a house keeps how it was begun, and both are saved with the colony):
   procedure Set_Roof_Timbers (On : Boolean);
   --  On (the default): its roof has timbers ("Add timber truss the the
   --  ends of the houses and cross member support to the sides of the
   --  houses perpendicular to the door, add trusses, ridge beam, and cross
   --  member support for the storehouse"): a truss in each gable end (a
   --  king post and a rafter under each slope, where daub was), tie beams
   --  across from eave wall to eave wall about every two metres; in a
   --  storehouse a truss on each tie beam and a ridge beam.  Raised with
   --  its frame, of its own logs.  Off (--no-roof-timbers): none.
   function Roof_Timbers return Boolean;
   --  **The truss runs to the ends of its wall, and is the same either side
   --  of its middle** (John, 2026-11-23: "can we extend the truss to the end
   --  of the wall? make it symmetrical, either add another support if the
   --  length is even?").  A gable's rafters met the wall's top beam three
   --  blocks in from either corner, and its king post stood at the lower of
   --  the two middle places of a span of an even number of blocks.  With
   --  this (and its roof's timbers) the line of each rafter goes on down
   --  through the wall's top corner to its corner post (three blocks of
   --  timber where there was daub, at either end of each gable), and an even
   --  span has two king posts side by side, in its gables and on a
   --  storehouse's tie beams, and two ridge beams.  Of its own logs: twelve
   --  blocks of timber more for an odd span, some forty-four for an even one
   --  (a log makes ninety-six).  A house keeps how it was begun, and both
   --  are saved (blob 45).  Set_Full_Truss (False), --no-full-truss: as
   --  before.
   procedure Set_Full_Truss (On : Boolean);
   function Full_Truss return Boolean;
   procedure Set_Window_Timber (On : Boolean);
   --  On (the default): a window's sill runs from the post on its one side
   --  to the post on its other, a lintel over it the same, and the wall to
   --  either side of the opening is of plank ("Fix floating timber for
   --  windows on houses, make the timber extend the length of the timber
   --  columns it sit's inside. Change the color of the first fraction of
   --  blocks around the window, like planks as trim").  Off
   --  (--no-window-timber): a sill a block wider than the window.
   function Window_Timber return Boolean;
   function House_Has_Timbers (K : Positive) return Boolean;   --  house K was begun with them
   function House_Has_Sills (K : Positive) return Boolean;
   Path_Level_B      : constant := 2;    --  a column is moved this far at the most (half a metre: his to tune)
   --  **A path is stepped where it meets trodden ground** (John, 2026-11-23:
   --  "we need to figure out a way to handle how paths and zone buildings
   --  meet up ... we have the .5m jumps where a path is extended from
   --  square").  A metre of path is brought to its own line, the square's
   --  path to its floor's level, each by itself: where one met the other, or
   --  the land stepped under one, trodden ground lay half a metre (two
   --  blocks: the most a serf climbs) off the trodden ground beside it.  When
   --  a metre is laid, the columns of path within Meet_Reach_B of it are
   --  looked at again: one that stands two blocks or more over trodden ground
   --  beside it has a block cut off it; one that lies two blocks or more
   --  under ground that is never moved has a block of earth put under it;
   --  and so on until none does, or it has been moved Meet_Most_B blocks.
   --  So a jump of half a metre becomes two steps of a quarter, a quarter
   --  metre apart.  Never moved: the square's own path, the strips kept for
   --  its walls, and any zone's ground (a floor, a door's way).  The earth is
   --  the turf's, as a hollow's is.  Set_Paths_Meet (False),
   --  --no-paths-meet: as before.  Not saved.
   Meet_Reach_B : constant := 8;        --  two metres round the metre laid
   Meet_Most_B  : constant := 2;        --  a column is moved this many blocks at the most when a metre is laid
   procedure Set_Paths_Meet (On : Boolean);
   function Paths_Meet return Boolean;
   function Path_Columns_Stepped return Natural;   --  blocks cut off or put under a path so (a measure, not saved)
   --  **Of two paths that run side by side one leads, and the other is laid at its row** (2026-12-13; the rule
   --  set of 2026-12-12, rule 6; John, 2026-12-09: "the paths connect together along their length";
   --  2026-12-12: "pathways that run together ... built in a way that meshes").  A metre of path is brought to
   --  its own line, each path by itself (above), and the square's own path to its floor's level or left as
   --  its ground lies.  Counted first (colony_run --join-stats over the gate's site scripts, 514 runs): two
   --  ordinary paths side by side lie a block apart on one pair of block columns in sixty straight across the
   --  join, as level as a path lies across itself; **a path beside the square's own path on one pair in six**,
   --  and two blocks apart on one in fifty-six.
   --  The rule: of two stretches that run side by side **one leads for its whole length, chosen by nothing
   --  that the order of laying can change**: the square's own path, which is never moved to meet another;
   --  between two others the one ordered first.  The other's quarter metre straight across from a block
   --  column of the leader is laid at that column's row: its top where it is laid, and where it is still to
   --  lay the row its own laying would lay it at now (asked of Lay_Metre itself, as Path_Row_To_Be asks).  **It
   --  is the step of a block between two lanes that is closed**: a quarter metre follows where the leader's
   --  row lies Join_Step_B off its own line at the most, and whole or not at all (every block column of it
   --  within Path_Level_B of that row).  Two blocks or more apart there is a bank between the two, and each
   --  keeps its line: tried without that limit at the tests' square at 45 degrees, where the square's own path
   --  lies at its floor's level two blocks under the path beside it, the upper lane was a ragged shelf with a
   --  ridge of earth between the two.  The leader never asks the other.
   --  Set_Join_Level (False), --no-join-level: each by its own line, as before.  Not saved.
   Join_Step_B : constant := 1;
   procedure Set_Join_Level (On : Boolean);
   function Join_Level return Boolean;
   --  **A door's way meets its path as it lies** (the same message: "we
   --  have blocks that aren't knocked down").  A hovel's way out is planned
   --  when the hovel is placed, against the ground where it will meet its
   --  path (Door_Row): a landing level with the floor, then a block a column
   --  to that ground.  The path is laid afterwards, brought to its own line
   --  or the square's level, and stepped where it meets other paths: so a
   --  step of the way stood a block over a path that had come to lie lower,
   --  or the way ended half a metre off it.  When its ground is ready, and
   --  again when it stands, the columns of its way past the landing are made
   --  again between the landing's level and the laid path's top beyond the
   --  way's end, a block a column from the path's side back (earth cut off
   --  or filled in; where the path lies further off the floor than the way
   --  has columns for, the last step is the higher).  Only where the path is
   --  laid there; not a storehouse's way, nor a hovel's whose ground is made
   --  where it is drawn turned.  Set_Door_Meet (False), --no-door-meet: as
   --  before.  Not saved.
   procedure Set_Door_Meet (On : Boolean);
   function Door_Meet return Boolean;
   --  Keep an intact graded approach where the street meets its last tread.
   procedure Set_Door_Treads (On : Boolean);
   function Door_Treads return Boolean;
   --  The landing crew refits the neighbouring retaining walls. These
   --  measures count individual blocks since reset. Neither is saved.
   procedure Set_Landing_Walls (On : Boolean);
   function Landing_Walls return Boolean;
   function Landing_Blocks_Lifted return Natural;
   function Landing_Blocks_Laid return Natural;
   function Door_Columns_Remade return Natural;    --  columns of doors' ways made again so (a measure, not saved)
   --  **Where a stair lands** (a count, read from the ground, for the rule set of 2026-12-12; John: "if a
   --  pathway rises .25m in front of a stair then the stair is uneven the landing need to be level").  Every
   --  way from a house's door to its path whose path is laid before all of its width (a hovel's, the
   --  storehouse's), and every stair of the square: Ways; those of them with a stair, the path more than a
   --  block off the floor: Stairs; and those whose path does not lie at one row across the way's width, a
   --  way's and a stair's: Uneven, Uneven_Stairs (Most: the most blocks between the path's lowest and its
   --  highest before one).  First_X, First_Y: where the first uneven one meets its path.
   --  **A stair's landing is level** (the rule set of 2026-12-12, rule 5: "the landing need to be level").
   --  A path is laid to its own line and steps a block wherever the land does; a way from a door is made a
   --  block column at a time to the path's top beyond its end.  Where the path stepped within the way's
   --  width half the stair had a step more than the other half.  Now the path's own block columns before a
   --  way (across its width, a path's width out) are brought to one row, the lowest any of them lies at:
   --  cut, never filled, by no more than Path_Level_B, through earth alone; never the square's own path.
   --  Made when the way is made to its path (its ground ready, its house standing) and when a metre is laid
   --  before it; the path beyond it is stepped to it, and a seam's stepping does not move it after.
   --  Set_Stair_Landing (False), --no-stair-landing: the path as it lies, as before.  Not saved.
   procedure Set_Stair_Landing (On : Boolean);
   function Stair_Landing return Boolean;
   function Landing_Columns_Cut return Natural;    --  (a measure, not saved)
   type Landing_Count is record
      Ways, Stairs : Natural := 0;
      Uneven, Uneven_Stairs : Natural := 0;
      Most : Natural := 0;
      Square_Stairs, Square_Uneven : Natural := 0;      --  (of them: the square's)
      First_X, First_Y : Float := 0.0;
   end record;
   function Stair_Landings return Landing_Count;
   Path_Level_Span_B : constant := 4;    --  and the line smoothed over a metre before and a metre behind
   procedure Set_Stretches (On : Boolean);
   --  On (the default): a path is laid a stretch to a serf, as above.  Off:
   --  as it was before stretches, for the older reference logs: anyone at
   --  an extra task lays the metre with the least way to it, one metre at a
   --  time, several to a stretch.  Saved with the colony.
   function Stretches return Boolean;
   --  Paths and zones never share ground.  A path is laid round a zone: one
   --  whose line would run through zoned ground is refused whole, and one
   --  that only brushes a zone leaves the zone's blocks as they are.  (The
   --  other way round, ground a path lies on can never be zoned: see zones.)
   function Path_Refusal return String;   --  why the last Lay_Path laid nothing ("" if it laid some)
   function Path_Count return Natural;
   function Path_End (K : Positive; Second : Boolean) return Vec3;
   function Near_Path (X, Y, Within_M : Float) return Boolean;
   function On_Path (X, Y : Float) return Boolean;   --  that ground is a path's own
   --  **A laid path is taken** (John, 2026-12-05: "serfs walk along a pathway to get to the forest to cut
   --  it down instead of taking the path, they take a direct route to the stockpile instead"; read: the
   --  band is to take a laid path where it runs the way they are going).  The band's ways are chosen with
   --  a footpath's going reckoned Path_Pull_X times as fast again as it is walked (Castle.Nav.Set_Path_Pull:
   --  the spec there has the sum, and what it costs the search): a path half as long again as the straight
   --  way over turf is now the way taken.  Nobody walks faster for it; a herd's way is as it was.  First
   --  value of mine: his to tune.  Set_Path_Pull (False), --no-path-pull: a way chosen by its time alone,
   --  as before.  Not saved: the walking map is told at every step of the colony.
   Path_Pull_X : constant := 1.5;
   procedure Set_Path_Pull (On : Boolean);
   function Path_Pull return Boolean;
   --  **A path no zone is attached to is taken away** (John, 2026-11-28:
   --  "pathways not attached to zones can be marked for removal").
   --  Remove_Path (X, Y): the stretch whose strip that ground is on, and
   --  with it the stretches that carry on from it end to end in a line, each
   --  way as far as one a zone is attached to (which stays, with what lies
   --  beyond it).  A zone is attached to a stretch where its ground lies
   --  alongside it, within a block of its edge (not beyond its end: a path
   --  that branches from a path a zone fronts on is not that zone's).  The
   --  path round the square the colony was founded on is never taken away.
   --  They are gone at once: out of the list (the stretches after them
   --  renumbered, and whoever had one of them to lay told so: it thinks
   --  again), what of them was still to lay never laid, and what was laid
   --  turned back to bare earth where it is no other path's and no zone's,
   --  on ground that is in (nobody digs it; the ground keeps the level it
   --  was laid at, its steps and its stone).  Stretches: how many were taken
   --  (0: none, and Path_Removal_Refusal says why); Metres: their length.
   --  Nothing new is saved: the list is the shorter.  For_Path_Removal: the
   --  block columns of the stretches a Remove_Path there would take, each
   --  with the row of its top (-1: none found), for whoever shows it before
   --  it is ordered; nothing is changed.
   procedure Remove_Path (X, Y : Float; Stretches : out Natural; Metres : out Natural);
   function Path_Removal_Refusal return String;   --  why the last Remove_Path took nothing ("" if it took some)
   procedure For_Path_Removal (X, Y : Float; Visit : not null access procedure (Bx, By, Zr : Integer));
   function Paths_Removed return Natural;         --  stretches taken away by Remove_Path (a measure, not saved)

   ------------------------------------------------------- stockpiles

   Max_Cells : constant := 1_024;
   --  **A place is made level when something is first put on it** (John,
   --  2026-11-23: "the straw half in the ground and half outside, I don't
   --  know what the solution for that is, we might have to flatten
   --  stockpiles").  A place is a square metre, sixteen block columns, and
   --  what lies on it is drawn at the height of its middle; on ground that
   --  steps under it, the columns a block higher stood through whatever lay
   --  there and those a block lower left it over air.  From the moment a
   --  place of a stockpile holds something, or has something on its way,
   --  its block columns are brought to the place's own level: a block or two
   --  cut off or put under (Place_Level_B at the most), their tops as they
   --  were.  Each place by itself: a stockpile on a slope becomes steps a
   --  metre square, and nothing is moved under a place nothing is put on.
   --  Not the stockyard's (its ground is levelled whole with its
   --  storehouse's), nor under a tree's foot, through water or under the
   --  cart.  The earth is the turf's, as a path's hollow is.  **This, each
   --  place by itself and Place_Level_B at the most, is the stockpile with
   --  --no-pile-flat**: by default since the night of 2026-12-11 all a
   --  stockpile's ground is brought to one level as it is put down, as far
   --  as Flat_Most_B, its places used or not (Set_Pile_Flat; "A stockpile
   --  is one level", below, says what Level_Places does then).
   --  Set_Place_Level (False), --no-place-level: as before.  Not saved.
   Place_Level_B : constant := 3;
   procedure Set_Place_Level (On : Boolean);
   function Place_Level return Boolean;
   function Places_Levelled return Natural;     --  places with a block moved so (a measure, not saved)
   function Place_Blocks_Moved return Natural;  --  and blocks cut off or put under
   procedure Zone_Stockpile (X0, Y0, X1, Y1 : Float; Cells : out Natural);
   --  A stockpile on the lot between two corners (metres, in either order;
   --  the first is the side of a path it is on), and only if it comes
   --  within a metre of a path's edge.  The lot is laid out the way zones are (see
   --  zones): turned to lie along its path, drawn out to the path's edge,
   --  stopping at any path and at any other zone.  Things are put down in
   --  places 1 m square, set out in rows along the lot; a place with
   --  anything standing on it (a bush, a log, a stone), or a top more than
   --  half a metre off level, or part of it off the lot's ground, is left
   --  out.  Grass and grain on the places are cut, so what is put there
   --  can be seen (the rest of its ground keeps its grass).  Cells: how
   --  many places it got (0: refused, and Stockpile_Refusal says why).  One
   --  zoning is one zone.
   function Stockpile_Refusal return String;   --  why the last Zone_Stockpile was refused ("" if it was not)
   --  Its overflow (John, 2026-11-17: "for the 5 blocks of overflow, if
   --  there is no space in the stockpile, just have them use 5 free blocks
   --  around the stockpile as an overflow to set things down so they arent
   --  carrything them everywhere, and then they won't collect anymore until
   --  space frees up").  A stockpile zoned with the overflow on gets up to
   --  Overflow_Places places more just outside its lot: 1 m square on the
   --  lot's whole metres, in the ring round it, each wholly on free ground
   --  (no path's, no zone's, nothing on it but what grows and is cut,
   --  within half a metre of level), those nearest a path first.  Their
   --  ground is the zone's and they are its places (Cell_View.Overflow).
   --  A load goes to an ordinary place while one takes it, and only then
   --  to an overflow place; nobody sets out to bring in a kind no ordinary
   --  place has room for (Room_For: a gatherer now, as a porter, a forester
   --  hauling and a hunter already did); and what is taken out of the
   --  stores is taken from an overflow place first.  Set_Overflow (False),
   --  --no-overflow: no overflow places, and a gatherer picks with nowhere
   --  to put what it picks, as before.  Saved with the colony.
   --  Off since 2026-11-18 (John: "remove overflow"): no stockpile gets
   --  overflow places unless Set_Overflow (True), --overflow.
   Overflow_Places : constant := 5;
   procedure Set_Overflow (On : Boolean);
   function Overflow return Boolean;

   --  The stockpile's last places as the signal (John, 2026-11-17: "Change
   --  stockpile to a onetime placement of a 10x10 zone, remove overflow,
   --  use the last 10 blocks as a signal to the serfs to slow/cease
   --  production if the stockpile gets full").  While the stores' empty
   --  ordinary places are no more than Last_Places, they are kept for the
   --  loads already in hands or lying out (a forester's felled logs, a
   --  hunter's kill): nobody sets out to bring in a load that would need
   --  one of them (a gatherer, a porter, a forester felling, a hunter), and
   --  what has a place of its own kind with room still goes there (so the
   --  bringing in slows, and stops when nothing has room).  Whoever is held
   --  back says so ("the stockpile is nearly full: nothing more brought
   --  in") and rests at the camp until there is room.  A place is "ordinary"
   --  as for the overflow: not a storehouse's fitting, not closed.
   --  Never more than a tenth of the stores' ordinary places are kept (his
   --  ten are of a hundred): a scripted stockpile of fewer than ten places
   --  keeps none.  Set_Last_Places (0), --last-places 0: none kept, as
   --  before.  Saved.
   Last_Places : constant := 10;
   procedure Set_Last_Places (N : Natural);
   function Last_Places_Kept return Natural;

   --  The storehouse (the stockpile's second pass; John, 2026-11-17: "On
   --  the second day, the advisor asks the player to zone more area, if the
   --  stockpile isn't big enough, to build the storehouse, the stockpile
   --  will then be "upgraded" if it meets the requirements, the builders
   --  will build a stockhouse, compact the land of the stockpile, build a
   --  fence with a gate, build coverings for outside materials ... But we
   --  aren't doing the player and advisor thing just yet, so just simulate
   --  the request").  On the second morning after the stake is raised
   --  (Store_Morning_H on the day after) the request is made: the first
   --  stockpile whose places make a lot of at least Storehouse_Lot_M by as
   --  much, square to the block grid, with ground for it, is upgraded; with
   --  none, the request stands (Storehouse_Note says so) and is looked at
   --  again every game hour.  Upgraded, a storehouse
   --  (Castle.Buildings.Storehouse_Design) is begun at the end of its lot
   --  nearest the stake, its door toward the path with the places before it
   --  for staging (Store_Yard_B), and its yard laid out round it: the
   --  places under it and before it are closed (what lies on them is taken
   --  away first, by its builder, or eaten), then the builders raise it as
   --  they raise a hovel, from the stores, and then beat the yard's ground,
   --  fence it with a gateway before the door, and raise the coverings
   --  along its back.  It is nobody's home.  Set_Storehouse (False),
   --  --no-storehouse: none, as before.  Saved with the colony.
   --
   --  **Since 2026-11-18 it goes on a stockyard, never on a stockpile**
   --  (John, 2026-11-17: "Keep stockpile, move storehouse to a new stockyard
   --  zone.  Storehouse to be built with doors at each end of the building,
   --  the fence is to be placed around the stockyard with the gates
   --  extending from the storehouse, inline with the inside wall of the
   --  storehouse to the stockyard").  A stockyard is zoned corner to corner
   --  beside a path (Zone_Stockyard): a lot square to the block grid
   --  whatever way its path runs, at least Stockyard_Least_M each way and
   --  Stockyard_Most_M at most, its side toward the path drawn out to it (as
   --  far as Yard_Snap_M: beside a path aslant, the ground between); one,
   --  placed once.  It is a stockpile's zone marked as the yard (its places
   --  are places like any, all closed until the storehouse stands).  The
   --  second morning's request is for a stockyard now; on one, the
   --  storehouse is begun in the middle of its front: its length along the
   --  path, Store_Yard_B of staging before it, a door in each end, its yard
   --  behind it fenced, a gateway beside each end in the line of its back
   --  wall, coverings along the back.
   Storehouse_Lot_M  : constant := 15.0;
   Stockyard_Least_M : constant := 15.0;
   Stockyard_Most_M  : constant := 25.0;
   Yard_Snap_M       : constant := 12.0;
   --  **The stockyard put down whole** (John, 2026-11-21: "For the stockyard, lets expand the zones
   --  to 20x20"; his design of 2026-11-20 for zones put down with their paths: "placements",
   --  below).  One box Stockyard_Side_M square with its path along its front, held by its middle
   --  and turned as a stockpile's is (Place_Box with Stockyard_Box).  Its places lie on its own
   --  whole metres from its front's beginning, all of them taken or none (a stockyard is all of
   --  its lot).  Its front is the side its own path lies along, whatever other path is nearer
   --  (a stockyard zoned between two corners fronts the nearest), and its storehouse stands
   --  measured from that path's edge.  **The storehouse is tried on the planned ground before
   --  anything is laid**: what Plan_Box says would be taken, Place_Box takes, and where no
   --  storehouse could stand no path is laid for one.  One, placed once, as ever.
   --  Set_Yard_Box (False), --no-yard-box: the player's stockyard is zoned corner to corner, 15 to
   --  25 metres, as before.  Not saved: it speaks of the tool.  Zone_Stockyard (two corners) stays
   --  the scripts' and the checks' (--stockyard); --stockyard-box X Y WAY is the box.
   Stockyard_Side_M  : constant := 20.0;
   procedure Set_Yard_Box (On : Boolean);
   function Yard_Box return Boolean;
   --  **The storehouse's size, and how near its path it stands** (John, 2026-11-21: "bring the
   --  storehouse forward 3m towards the path so that the fenced area becomes 3m deeper, add 2m to
   --  the width of the storehouse, so that it is now 8x12").  Read as the result he names: today's
   --  5 m by 10 m with the 3 m and the 2 m he gives, 8 m back from its front wall and 12 m along
   --  it, its front wall 3 m nearer its path.  Set_Store_Size says, in blocks, the walls of a
   --  storehouse begun from now on (along its front, and back from it) and the stockyard's ground
   --  before its front wall: 48 by 32 with 6 unless told (Castle.Buildings.Store_W_New_B ..);
   --  40 by 20 with 18 is the storehouse of before.  Whole metres along and back (multiples of
   --  four), the staging two more than a multiple of four: its walls stand on its places' lines.
   --  **A storehouse keeps what it was begun with** (its walls are saved with it since blob 44; one
   --  of an older blob is 40 by 20; its staging is its yard's own, saved always).  Not saved
   --  itself: it speaks of the next one.  --storehouse LONG DEEP STAGING, in metres.
   --  **Beside a path at 45 degrees the staging is no less than keeps the storehouse's own blocks
   --  on its own ground**: they stand square to the grid about its middle and are drawn turned,
   --  so a corner of them reaches further toward the path than its front wall is drawn: 14 blocks
   --  (3.5 m) for either size.  Nearer, a corner stood across the path (28 block columns of today's
   --  storehouse, with 6).  The plan refuses any place where they would not all be its stockyard's.
   procedure Set_Store_Size (Long_B, Deep_B, Staging_B : Positive);
   function Store_Long_B return Positive;
   function Store_Deep_B return Positive;
   function Store_Staging_B return Positive;
   --  **Beside a path at 45 degrees a stockyard is laid out along the path**
   --  (John, 2026-11-20, of three ways put to him: "go on with the second way
   --  for the stockyard").  Its lot is the whole metres its two corners span
   --  along and across the path's way, as a stockpile's is; its places, its
   --  ground, its fence, its gateways and its coverings are made for real
   --  along the path, block by block on the grid (so its fence and its
   --  coverings' edges are stepped).  Its storehouse's own blocks stand
   --  square to the grid about its middle and are drawn turned an eighth,
   --  as a turned hovel's are, so that it lies along the path among them.
   --  **Once its walls and roof are up, the feet go by the storehouse as it
   --  is drawn** (Castle.Nav.Set_Drawn): its walls as drawn are walls, its
   --  two doorways as drawn are the ways in, and where its blocks stand is
   --  walked as the yard it is.  So whoever is in it, and whatever lies in
   --  it, is where it is seen, and nothing is drawn through the turn but
   --  its builder while its frame, walls and roof go up.  A stockyard beside
   --  a straight path is as before.  Set_Yard_Turn (False), --no-yard-turn:
   --  square to the grid beside any path, as before.  Saved.
   procedure Set_Yard_Turn (On : Boolean);
   function Yard_Turn return Boolean;
   --  **A covering's roof is smoothed** (John, 2026-11-20: "The outdoor roof
   --  covering needs a smoothing pass"; of the roofs, 2026-11-12: "the
   --  builders smooth the roofs so they don't step, rounded edges around the
   --  peremeter").  Once a storehouse's coverings are up, its builder goes
   --  over each one's roof again, a row at a time from its front, as it
   --  trims a hovel's thatch (work alone: nothing is carried); a row so
   --  smoothed is drawn as part of one plane from the covering's front edge
   --  to its back, its edges rounded (Yard_Pieces; its blocks stay, laid as
   --  pieces: Castle.Blocks.Piece).  Said when a storehouse is begun, and
   --  kept with it.  Set_Smooth_Covers (False), --no-smooth-covers: stepped,
   --  as before.  Saved.
   procedure Set_Smooth_Covers (On : Boolean);
   function Smooth_Covers return Boolean;
   --  **The fence of a stockyard along a path at 45 degrees is drawn along
   --  it** (his question of 2026-11-20: "what do you think about turning
   --  the fence too?"): its posts stand where they are laid, each a column
   --  of blocks, and its rails, and the planks over its gateways, are laid
   --  as pieces and drawn straight, post to post (the planks: from the
   --  gateway's post to the storehouse's corner as it is drawn); their
   --  blocks stay where they are laid, stepped along the line, and are what
   --  the feet meet.  Said when a storehouse is begun, and kept with it.
   --  Set_Fence_Pieces (False), --no-fence-pieces: stepped, as before.
   --  Saved.
   procedure Set_Fence_Pieces (On : Boolean);
   function Fence_Pieces return Boolean;
   --  **The player removes a stockpile** (John, 2026-11-23: "the stockpile
   --  zones just disappeared at some point, let the player remove them if
   --  they want to").  Nothing but this order takes a stockpile away.
   --  Remove_Stockpile (Z): its places are closed from that moment (nothing
   --  more is put there, and what lies there is taken from first by whoever
   --  takes from the stores); a porter with empty hands carries what lies
   --  there to a place with room elsewhere, a load at a time, before it
   --  fetches anything; and when nothing lies there, nothing is on its way
   --  there and nobody is coming for anything, the stockpile is gone: its
   --  ground is no zone's and its places are no more.  An empty one is gone
   --  at the next colony second.  With no room anywhere else what lies there
   --  stays, and so does the stockpile, closed.  On False: the order taken
   --  back, its places open again (one a tree stands in stays closed).  Never
   --  the stockyard, whose storehouse is built on it (refused).  The zones
   --  after it keep their numbers.  Saved (blob 46).
   procedure Remove_Stockpile (Z : Positive; On : Boolean := True);
   function Removal_Refusal return String;       --  why the last Remove_Stockpile was refused ("" if it was not)
   function Stockpiles_Removed return Natural;   --  gone so, all told (a measure, not saved)
   --  **A stockpile designated for a purpose** (John, 2026-12-09: "The stockpiles are going to become
   --  purpose designated stockpiles.  So the stockpiles will be built next to a forest.  The player
   --  can designate as a lumber yard, where the serfs will build a little campfire there, because the
   --  lumber yard is going to become like a lumber camp"; his document since 0.17: "Next to a forest
   --  the player can designate it a lumber yard").  Designate_Stockpile (Z, Lumber_Yard): stockpile Z
   --  is a lumber yard from then on.  Refused for anything but a stockpile that stands (not the
   --  stockyard, not one ordered removed), and unless it lies next to a forest: Yard_Wood_Trees
   --  standing trees or more within Yard_Wood_M of the box round its ground (Trees_Beside; apple
   --  trees, which grow alone in the open, are not counted; both figures are first values of mine:
   --  a forest stands a tree to almost every four metres, open land has one now and then).  A tree
   --  is counted from the generator's own list less those the band's index says are down, in a stack
   --  looked through with its ground in, whose trunk is gone: a wood whose ground is not in yet counts
   --  as it stands (the index alone takes a tree indexed while its stack was out as down for good).  Designate_Stockpile (Z, No_Purpose): a stockpile
   --  like any other again.  Designation limits new loads to the node's goods. Existing goods and
   --  incoming reservations stay put. A farmstead keeps seed out of routine cart
   --  collections. Porters share it with farms short of seed. Later, his:
   --  a fishing camp next to a stream, a mining camp next to a mine.  Set_Pile_Purpose (False),
   --  --no-pile-purpose: no stockpile is designated (the order is refused and no menu offers it; one
   --  designated before stays so, and can be made a stockpile like any other again).  The
   --  designation and the switch are saved (blob 71).
   type Pile_Purpose is (No_Purpose, Lumber_Yard, Farmstead, Orchard, Hunting_Lodge);
   --  Read the same ground before and after an order. An undisturbed
   --  clearing needs a scout before there can be a target.
   function Hunt_At (Z : Positive) return Castle.Hunting_Grounds.Report;
   function Lodge_Orders return Boolean;
   type Hunt_Phase is (Off_Hunt, Visiting_Lodge, Scouting, In_Pursuit, Bow_Drawn,
                       Fetching_Kill, Lifting_Kill, Taking_Home, Dressing_Kill);
   type Hunt_View is record
      Phase : Hunt_Phase := Off_Hunt;
      Lodge, Clearing, Target, Prize, Receiver : Natural := 0;
   end record;
   --  The active assignment only. A carcass may have changed hands.
   function Hunt_Of (I : Positive) return Hunt_View;
   --  An orchard tends standing fruit trees within three eight-metre
   --  spacings of the lot. Two orchards never count the same tree.
   Orchard_Reach_M : constant := 24.0;
   type Orchard_View is record
      Standing, Ripe, Picking, Young, Set_Out : Natural := 0;
      In_Season, Has_Room : Boolean := False;
   end record;
   function Orchard_At (Z : Positive) return Orchard_View;

   --  Two empty places for a bench, two to stand before it. Skeps are
   --  filled in order, so the first Occupied openings have traffic.
   type Apiary_View is record
      Ordered, Built, Flying : Boolean := False;
      X, Y, Z, Yaw : Float := 0.0;
      Skeps, Occupied : Natural := 0;
      Weaving, Raising : Float := 0.0;
      Selected, Keeper, Cut, Missing : Natural := 0;
      Swarm : Boolean := False;
      Branch : Vec3 := (0.0, 0.0, 0.0);
      Tilt : Float := 0.0;
   end record;
   --  **A farmstead's granary**, the first tier of the design's: a raised crib of posts and planks under thatch
   --  (Castle.Buildings.Granary_Design).  Ordered at a farmstead put down whole; it stands on the farmstead's
   --  own level places, three by two inside its walls and the row round them, toward the back of the lot with
   --  its hatch toward the front path.  Nothing is built on the order: the places are closed, whoever builds
   --  carries off what lies there and raises it from the ground outside, from its posts to its thatch.
   --  Once it stands the places within it are its own (Crib, the last Fitting): one for seed grain, one for
   --  vegetable seed, four for grain.  Nobody goes in: whoever stores or fetches there stands on the ground
   --  before the hatch and reaches through it.  The farm's harvest goes into it first, and a porter carries in
   --  what of it lies out on the lot; the stockhands leave it there, for the pot and the next sowing.
   --  Ordered down, its places are shut, whoever is to take it down carries out what it holds first, and it
   --  comes down as it went up.  One of which nothing is laid yet is given up at once.  The order can be taken
   --  back.  Its stockpile ordered removed orders it down, and goes when it is gone; its stockpile given
   --  another purpose leaves it standing.
   --  First values of mine: its size and its place on the lot, and what each of its places is for.
   --  Set_Granary (False), --no-granary: none can be ordered, as before 2026-12-22.  Not saved.
   procedure Set_Granary (On : Boolean);
   function Granary_Rule return Boolean;
   Crib_Near_M : constant := 2.0;     --  this near its lot a load of what a granary keeps is taken there first
   procedure Order_Granary (Z : Positive; On : Boolean := True);
   function Granary_Refusal return String;                  --  why the last order was refused ("": it was not)
   function Granary_Of (Z : Natural) return Natural;        --  the house that is farmstead Z's granary (0: none; and
                                                            --  how far on that is: Granary_At)

   procedure Order_Apiary (Z : Positive; On : Boolean := True);
   function Apiary_At (Z : Positive) return Apiary_View;
   function Apiary_Needs (Z : Positive) return String;
   function Hive_Action (I : Positive) return Castle.Poses.Hive_Work;
   function Hive_Phase (I : Positive) return Float;
   function Fitting_Hive (I : Positive) return Boolean;
   Yard_Wood_M     : constant := 30.0;    --  how near a forest is "next to" (metres from the box round its ground)
   Yard_Wood_Trees : constant := 12;      --  and how many standing trees that near are a forest
   procedure Designate_Stockpile (Z : Positive; To : Pile_Purpose);
   function Designation_Refusal return String;   --  why the last Designate_Stockpile was refused ("" if it was not)
   function Trees_Beside (Z : Positive) return Natural;
   --  The standing trees, apple trees left out, whose trunks stand within Yard_Wood_M of the box
   --  round zone Z's ground (0: no such zone, or no trees are known to the colony).
   function Trees_Round (X0, Y0, X1, Y1 : Float) return Natural;
   --  The same of any box of ground (metres; for the tools: what a stockpile put down there would count).
   procedure Set_Pile_Purpose (On : Boolean);
   function Pile_Purposes return Boolean;
   --  --no-node-stores restores mixed deposits and work from the stake (a run option, not saved).
   procedure Set_Node_Stores (On : Boolean);
   function Node_Stores return Boolean;

   --  A survey on working farmsteads. These are revisable plans for
   --  nearby open ground. A player order always takes precedence.
   procedure Set_Farm_Strips (On : Boolean);
   function Farm_Strips return Boolean;
   function Farm_Groups (Z : Natural) return Natural;
   procedure Expand_Farm (Z : Natural);
   function Long_Strips (Z : Natural) return Boolean;
   procedure Set_Long_Strips (Z : Natural; On : Boolean);
   --  Seek longer runs when surveying fresh or idle ground. Changing
   --  this order never shortens a marked strip or moves a crop.
   procedure Set_Field_Work (On : Boolean);
   function Field_Work_On return Boolean;
   function Sowing_Pose (I : Positive) return Float;  --  -1 away from the field, else progress through a cast
   function Field_At (Z : Positive; N : Castle.Arable.Number) return Castle.Arable.Strip;
   function Field_Work (Z : Positive; N : Castle.Arable.Number) return Castle.Arable.Plan;
   --  Applies when a camp lot is planned. Existing lots keep their own geometry.
   procedure Set_Camp_Bay (On : Boolean);
   procedure Set_Camp_Terrace (On : Boolean);
   --  **A lumber yard's campfire** (his words above: "where the serfs will build a little campfire
   --  there"; his pages of 2026-12-09 draw a small round thing inside the lumber stockpile, which I
   --  read as it).  A stockpile designated a lumber yard has a campfire inside its own ground: on
   --  the place next the middle of its front, one in from its path (one zoned corner to corner: next
   --  its middle; never a place a trunk, rock or a boulder is in) (mine); that place and those
   --  round it (within Yard_Fire_Clear_M of its middle: nine of a hundred) are places no more, so
   --  nothing is stored against the fire, and what lies on them is carried off first, to places
   --  with room.  The band builds it, as an extra task, of what its row of his document takes
   --  (make_campfire: 2 of rock, 2 of wood; Castle.Recipes.Campfire): stone from a stockpile's
   --  places or the square's corners if they hold some the houses do not want, else prised off a
   --  boulder as the hearth's is; logs from the yard's own places, by a forester (without waiting
   --  for a place at an extra task: the yard's fire is the foresters' own, as the square's camp is
   --  the cook's) or by the cook at an extra task: it waits for the yard's first logs.  Nobody who
   --  carries no logs carries one for it, to it or off its places.  Nothing of it is taken from the
   --  stockyard.  With both there it stands and burns on its own wood, Log_Hours a log (mine: the
   --  row's wood is its first fire).  From then on it burns as the square's fire does (a log
   --  Log_Hours, then Die_Down_Hours of embers, then out) and is tended by hand: a forester who is
   --  within Yard_Fire_Tend_M of it with empty hands of a morning (between waking and
   --  Yard_Fire_Till_H) and finds it out or dying down puts a log from the yard's own places on it.
   --  A log burns Log_Hours and glows Die_Down_Hours more, so on a day it is fed it is out by the
   --  evening (fed at six, it burns to two and glows to five) and it is out every night; on a day no
   --  forester works by it (foresters away felling further off, or building), it stays out.  Nobody
   --  comes to it from further off: it is the fire of those
   --  who work there (the tending is mine: he has said only that they build it).  **What it does not
   --  do yet**: warm anybody, cook, or be eaten at: the camp's cooked food and the camp's hovel are
   --  the second half of this step.  A lumber yard made a stockpile like any other again keeps a
   --  campfire that is begun or built where it stands, untended (one begun is left as it is: its
   --  sheet says so, and it is built on if the stockpile is made a lumber yard again); one not begun
   --  gives its places back.  Gone with its stockpile.  With the camp's labour off (Set_Labour) it
   --  stands the moment it has a place, on its own two logs, as the camp does, and nobody tends it.  Set_Yard_Fire (False), --no-yard-fire: no campfire is given
   --  a place, built or tended (one that burns burns out).  The fires and the switch are saved
   --  (blob 72).
   Yard_Fire_Clear_M : constant := 1.45;   --  places with their middles this near the fire's are kept clear
   Yard_Fire_Tend_M  : constant := 15.0;   --  it is tended by a forester who is this near it,
   Yard_Fire_Till_H  : constant := 13.0;   --  before this hour of the day (a log's eight hours on, it is bedtime)
   type Yard_Fire_View is record
      Turn    : Float := 0.0;             --  bearing of the lot and its ring of stones
      Stew, Delivered : Natural := 0;      --  cooked food here now and all carried here by cart
      Set     : Boolean := False;          --  it has a place
      Spot    : Vec3 := (0.0, 0.0, 0.0);   --  the middle of that place, on the ground
      Built   : Boolean := False;          --  it stands
      Stones, Logs : Natural := 0;         --  delivered for its building,
      Stones_Of, Logs_Of : Natural := 0;   --  of what its row takes
      Fuel_H  : Float := 0.0;              --  hours it burns on what is on it
      Ember_H : Float := 0.0;              --  burnt out: hours of its dying down left
      Heat    : Float := 0.0;              --  how well it burns, 0 (out) .. 1
      Burning, Dying : Boolean := False;
      Burnt   : Natural := 0;              --  logs it has taken, all told, its building's with them
   end record;
   function Yard_Fire (Z : Positive) return Yard_Fire_View;   --  (of no zone, or one with none: not Set)
   function Yard_Fires_Built return Natural;                  --  campfires built since the program began (a measure, not saved)
   procedure Set_Yard_Fire (On : Boolean);
   function Yard_Fires return Boolean;
   procedure Zone_Stockyard (X0, Y0, X1, Y1 : Float; Cells : out Natural);
   function Stockyard_Refusal return String;    --  why the last Zone_Stockyard was refused ("" if it was not)
   function Stockyard return Natural;           --  its zone (0: none zoned): the one in use, the working storehouse's
   --  **A stockyard replaced** (stage 6c, the rest of his second step of 2026-11-28: "if the player tries to
   --  remove the stockyard, they need to have built somewhere for stockyard goods and carts and stuff to go
   --  ... if they have they can mark it for removal and they can move everything to the new location, then
   --  begin the deconstruction"; "it can move laterally to another stockyard ... but not back to a
   --  stockpile").  Once the storehouse stands a second stockyard may be put down, the replacement: its
   --  storehouse is begun at once and built as the first was, and it stands shut, nothing put in it and
   --  nobody its stockman, until the first is ordered removed (Remove_Stockpile on the stockyard's zone).
   --  One replacement at a time; none while a stockyard is being moved out of.
   --  Set_Yard_Replace (False), --no-yard-replace: the stockyard is placed once, as before.  Not saved.
   procedure Set_Yard_Replace (On : Boolean);
   function Yard_Replace return Boolean;
   function Stockyard_Wanted return Boolean;    --  a stockyard may be put down now (none yet, or a replacement)
   function Spare_Stockyard return Natural;     --  the replacement's zone, not yet in use (0: none)
   function Leaving_Stockyard return Natural;   --  the zone of a stockyard ordered removed, being moved out of (0: none)
   function Store_Of (Z : Natural) return Natural;   --  the storehouse on stockyard Z, begun or standing (0: none)
   --  **The stockyard ordered removed** (Remove_Stockpile on its zone; his words above).  Refused, with
   --  "there is nowhere to put its stores", unless the replacement's storehouse stands.  Then, at once: the
   --  replacement is the stockyard in use (its places fitted out and open, the stockman's and the
   --  carpenter's, the lord's cart brought before it), and the one ordered removed takes nothing more.  The
   --  stockman and the stockhands, after what they bring out to the camp and the houses, carry what lies
   --  in it, a load at a time, to a fitted place or the ground of the stockyard in use, and a stockhand's
   --  cart takes it by the cartload to that one's staging (water by hand alone); never to a stockpile.
   --  They still take from it what they bring out, and nobody else takes there what they would not take
   --  in a stockyard.  When nothing lies in it and nobody is on an errand
   --  to it, its storehouse is taken down as a hovel marked for razing is (by a builder, block by block,
   --  its fence and coverings with it; half its wood and straw back to the stores; its beaten ground stays
   --  as ground); when that is gone the zone is (its path stays, as any path).  The order is not taken
   --  back.  The replacement itself may be ordered removed while it is not in use: taken down as far as it
   --  is built, and gone.
   function Yard_Moves return Natural;          --  (measures, not saved: loads one of them set out to carry out of
   function Yard_Astray return Natural;         --  it; those of them put down outside a stockyard;
   function Yard_Emptied_H return Long_Float;   --  when it was empty and its storehouse marked to come down, and
   function Yard_Gone_H return Long_Float;      --  when its zone was gone, in hours of the run, -1.0: not yet)
   --  (measures, not saved, read from the world when the last block of a storehouse taken down came off: the
   --  blocks of its blueprint still standing at their places, and the blocks of anything but ground and what grows on
   --  it over its floor's row in the block columns of its site; -1: none taken down in this run)
   function Store_Left_Standing return Integer;
   function Store_Left_Over_Floor return Integer;
   function Store_Left_Holes return Integer;    --  (and the blocks of its yard's beaten ground that are air: it stays as ground)
   --  The stockyard levelled, same as houses (John, 2026-11-17: "level the
   --  stockyard, same as houses"): all of its lot, from its staging to its
   --  back fence, is the storehouse's ground, brought to its floor's level
   --  by its builder before anything is raised, walled with stone where
   --  the land beside it stands more than a block over or under.
   --  Set_Yard_Level (False), --no-yard-level: the storehouse's own pad and
   --  the bank round it alone, its yard beaten as it lies.  Saved.
   procedure Set_Yard_Level (On : Boolean);
   function Yard_Level return Boolean;
   --  --no-yard-pad-limit replays steep stockyards from before the
   --  final floor and rim check. The original fall test still applies.
   --  Scenario only. Not saved.
   procedure Set_Yard_Pad_Limit (On : Boolean);
   --  The stores move into the stockyard (John, 2026-11-17: "When stockyard
   --  is built, change all deliveries and pickups to the stokyard from the
   --  stockpile").  When the storehouse stands, every stockpile's places are
   --  closed: nothing more is put there, what lies there is taken from
   --  first by whoever takes from the stores, and it is carried over a load
   --  at a time, by the stockman before it sorts and by a porter with
   --  nothing else to fetch, while a place of the stockyard has room for
   --  it.  The stockpile's zone stays, empty.  Set_Stores_Move (False),
   --  --stockpile-stays: the stockpile goes on beside the stockyard.  Saved.
   --  Making way (John, 2026-11-17: "need make sure serfs have a way to
   --  continue their work if they meet obstacles").  A builder lays no
   --  block where someone stands; one standing still there (at its work, at
   --  rest, asleep) steps aside to the nearest free ground and goes on with
   --  what it was doing; one walking through is waited for.
   --  Set_Make_Way (False), --no-make-way: the builder waits for as long as
   --  it stands there, as before.  Saved (blob 31).  Builders_Blocked_S: the colony
   --  seconds builders have waited so since the colony was founded or
   --  loaded, and the longest one wait (a measure, not saved;
   --  colony_run --who says them at the end).
   procedure Set_Ladder_Stay (On : Boolean);
   --  A builder thatching from its ladder is shown up it between two bouts
   --  too (Aloft; drawn only, nothing saved).  False: on the ground for the
   --  moment it thinks, as it was drawn before 2026-11-19.
   procedure Set_Make_Way (On : Boolean);
   function Make_Way_On return Boolean;
   function Builders_Blocked_S return Float;
   function Builders_Blocked_Longest_S return Float;
   function Stepped_Aside return Natural;   --  times someone has stepped aside for a block (a measure, not saved)
   function Places_Lost return Natural;     --  sleeping places by the fire given up, their ground built on or dug (the same)
   procedure Hold_Still (I : Positive; P : Vec3; Seconds : Float);
   --  For the checks, as Supply is: member I stood at P with nothing to do
   --  for that many colony seconds.
   procedure Set_Stores_Move (On : Boolean);
   function Stores_Move return Boolean;
   function Stores_Moved return Boolean;        --  the storehouse stands, and they have
   Store_Morning_H  : constant := 7.0;
   procedure Set_Storehouse (On : Boolean);
   function Storehouse_On return Boolean;
   function Storehouse return Natural;          --  its house (0: none begun)
   --  How the storehouse lies on its stockyard, in block columns (for measuring it: colony_run
   --  --box-stats): its walls; the ground before its front wall to its path's edge, the least and
   --  the most along its front (its staging); the yard behind its back wall to the lot's back, and
   --  beside each end to the lot's sides; and, on a stockyard put down whole, whether its front is
   --  the side that zone's own path lies along.  All nought with none begun.
   type Store_Lie is record
      W, D        : Natural := 0;
      Front_Least : Natural := 0;
      Front_Most  : Natural := 0;
      Behind      : Natural := 0;
      Left, Right : Natural := 0;
      Own_Front   : Boolean := False;
      Own_Out     : Natural := 0;       --  block columns its own blocks stand in that are not its stockyard's
      Own_On_Path : Natural := 0;       --  ground (a storehouse drawn turned stands square to the grid about
                                        --  its middle), and those of them that are a path's
   end record;
   function Storehouse_Lie return Store_Lie;
   --  (for the tools) **Where the stockyard's own stone stands**: of the outermost block columns of
   --  the storehouse's site (which is its stockyard's ground: all four hundred places of one put
   --  down whole), by the side they are on in its frame (1 its front, towards its path; 2 its back;
   --  3 its left; 4 its right; a corner counts for both its sides): how many there are, how many
   --  of them its plan makes of stone (a retaining wall: Plan_Of), how many of those hold higher
   --  ground back (their top over the yard's level) and how many hold the yard up over lower
   --  ground, and the most blocks of stone in one.  Inner: columns of stone that are not on its
   --  rim (a stair's treads, a step in its way).  Read from the world as it lies, as the builders
   --  will read it; all nothing with no storehouse begun.
   type Wall_Side is record
      Rim     : Natural := 0;
      Stone   : Natural := 0;
      Back    : Natural := 0;       --  holding higher ground back
      Up      : Natural := 0;       --  holding the yard up
      Highest : Natural := 0;       --  blocks of stone in the tallest
      Blocks  : Natural := 0;       --  of stone in all of them
   end record;
   type Wall_Sides is array (1 .. 4) of Wall_Side;
   --  And what each column of stone on the rim stands on, by the stockyard's design: Way, a tread of
   --  its stair or its way in from the path; Clear, the ground before the line of its back wall (its
   --  staging and beside the storehouse's ends, where there are no places); Fenced, the line its
   --  fence stands on (the sides from that line back, and the back); Goods, anything else: a place's
   --  ground where goods lie with no fence on it.  Once it stands, read again from what is there:
   --  Seen_Fence, columns of rim stone with the fence's timber over them; Seen_Clear, with no place
   --  or one kept clear; Seen_Goods, on a place that holds goods and no fence over it.
   --  And its only stair, the flight of the way to its storehouse's door (a house's: Is_Stair, where
   --  the path lies more than a block off the storehouse's floor): Stair, block columns of its
   --  site that are a step of it, on the rim or not (Way_Stair: those of the rim's stone that are);
   --  Rise, blocks between the path and the floor there (0: none; under 0: the path lies higher).
   --  Way_End: where its way in is (0 the middle of the storehouse's front, 1 and 2 the low and the
   --  high end of the stockyard's front, a corner of the zone); Way_Deep, the block columns from the
   --  front wall's line to the path's edge there.
   type Yard_Walls is record
      Side  : Wall_Sides;
      Inner : Natural := 0;
      Way, Clear, Fenced, Goods : Natural := 0;
      Stair, Way_Stair : Natural := 0;
      Rise  : Integer := 0;
      Way_End  : Natural := 0;
      Way_Deep : Natural := 0;
      All_Blocks : Natural := 0;       --  blocks of stone in all its site's columns, on its rim or not
      Floor_Row  : Integer := 0;       --  the row of its floor's top
      Stands : Boolean := False;
      Seen_Fence, Seen_Clear, Seen_Goods : Natural := 0;
   end record;
   function Stockyard_Walls return Yard_Walls;
   --  (for the tools) **How the land lies along a stockyard's front, against its floor**: at the
   --  two ends of its front (the front corners of the zone: Store_Door_W_B block columns of it, a
   --  block column in from the side's rim) and at the middle of its storehouse's front: the top of
   --  the ground just outside its own there (its path's), over those columns, in blocks over its
   --  floor (under 0: under it): Least and Most, and Mid, at the middle of them; Rim_Least and
   --  Rim_Most, the same of its own outermost column there; Deep, the least block columns of its
   --  own ground before its front wall's line there.  Read from the world as it lies; all nothing
   --  with no storehouse begun.
   type Front_Spot is (Low_End, Front_Middle, High_End);
   type Front_Bank is record
      Read      : Boolean := False;
      Least     : Integer := 0;
      Most      : Integer := 0;
      Mid       : Integer := 0;
      Rim_Least : Integer := 0;
      Rim_Most  : Integer := 0;
      Deep      : Natural := 0;
   end record;
   type Yard_Front is array (Front_Spot) of Front_Bank;
   function Stockyard_Front return Yard_Front;
   --  (for the tools: colony_run --yard-map) Every block column of the storehouse's site, which is
   --  its stockyard's ground: where it is in the world, the row its top is to be brought to, the
   --  lowest row of it that is to be stone (over its top: none of it), the row of the floor's top,
   --  and whether it is of the way in from the path, and a step of its stair.
   procedure For_Yard_Plan
     (Visit : not null access procedure (Bx, By, Top, Stone, Floor : Integer; Way, Stair : Boolean));
   --  (for the checks) Its stair is dug by itself: every patch of the storehouse's ground (the square
   --  metre it is made ready by) that holds a step of the stair holds no block column beside the
   --  way in.  True with no storehouse begun or no stair.
   function Yard_Stair_Whole return Boolean;
   function Storehouse_Note return String;
   --  What the advisor would say, simulated: "" before the second morning;
   --  then that the storehouse is ordered on the Nth stockpile zoned
   --  (Stockpile_Number), or that a
   --  stockpile of 15 m by 15 m is wanted for it.
   function Storehouse_Note_Key return Natural;  --  moves when the note does
   function Stockpile_Number (Z : Positive) return Natural;
   --  Zone Z counted among the stockpiles, first zoned first (0: not one):
   --  what a note calls it, since the player sees no zone's number.
   --  A stockpile's ground reaches at least Stockpile_Least_M along its
   --  path and as far across it, or it is refused (John, 2026-11-17: "make
   --  the minimum zoning area 15x15m for the stockpile, it can be larger
   --  the workers will adapt, but that will fit the storehouse with the 5m
   --  of staging area at the front, the fence and coverings for the
   --  outdoor stocks").  Measured on the ground the lot fills (drawn out to
   --  its path), a block and a half spared for a lot that lies aslant the
   --  block grid.  Set_Stockpile_Least (0.0), --stockpile-least 0: any size, as
   --  before.  Saved with the colony.
   Stockpile_Least_M : constant := 15.0;   --  (the first pass's; since 2026-11-18 no least is set unless asked:
                                           --  the storehouse goes on a stockyard, and the player's stockpile is
                                           --  Stockpile_Side_M square)
   procedure Set_Stockpile_Least (Metres : Float);
   function Stockpile_Least return Float;
   function Stored (K : Item_Kind) return Natural;      --  in every stockpile
   procedure Supply (K : Item_Kind; N : Natural; Placed : out Natural);
   --  N of K put straight into the stockpiles (cells already holding K
   --  with room first, then empty ones), as if brought in: for scripted
   --  starts and the checks.  Placed: how many found room.
   function Cell_Count return Natural;

   --  The storehouse used (the stockpile's third pass, 2026-11-17; John:
   --  "When the stockhouse is completed, we upgrade a serf to manage the
   --  stockhouse, who will organize the stockpile, a carpenter will also
   --  come about from the builders ... A carpenter will build barrels and
   --  shelves in the storehouse, the stockman will pack the barrels with
   --  meat and salt, porters can also begin bringing water to stockhouse
   --  ... hides placed on the self.  We need to let the stockman pile the
   --  wood and straw under the coverings, and they need to extend across
   --  blocks so he can stack them higher ... we need to watch stone as
   --  well", and on the barrels: "barrels of water is not a good storage
   --  idea for berries and apples. So they can just be stacked in the
   --  baskets in the storehouse by the stockman").  When the storehouse
   --  stands its stockpile's places are fitted out (Fit_Storehouse): the
   --  places inside it on its plank floor, but the row by its door kept
   --  clear: along its long walls a shelf to each place for hides (two of
   --  Shelf_Places), in its two back rows barrels (Water_Barrels of them,
   --  the nearest its yard side, for water, the rest for meat), the rest
   --  floor for baskets (berries, apples, vegetables, grain) and sacks of
   --  salt; the yard's places under a covering hold Cover_Holds times as
   --  much wood, straw or stone, stacked higher; the places along the
   --  outside of its long wall on the yard's side a ladder each, leaned
   --  against the wall.  Shelves and barrels stand only once the carpenter
   --  has made them (Made).  A place fitted out takes only what it is for,
   --  and only from the stockman, but for water, which porters pour into
   --  the water barrels; anyone takes from any place.
   type Fitting is (Ground, Floor, Shelf, Meat_Barrel, Water_Barrel, Cover, Lean, Kept_Clear, Staging, Crib);
   --  (Crib: a place within a farmstead's granary, not the storehouse's: "A farmstead's granary".)
   --  (Kept_Clear: no place at all: the stockyard's staging, the ground beside the storehouse's ends,
   --  under its walls, and inside it by each door.  Saved by position.)
   --  **The staging area is where the band brings things to the stockyard** (John, 2026-11-28: "The
   --  area outside the gate and doors at the storehouse is the staging area, the serfs don't enter
   --  into the stockyard/storehouse to get resources, the stockman does that"; and, asked whether to
   --  deepen it: "Yes deepen the staging size, and right now the serfs don't use it, I see them
   --  bringing their resources into the fenced in area right now").  Staging: a place on the ground
   --  before the storehouse's front wall, along its length, off its way in: it takes anything but
   --  water, from anyone but the stockman, a place's own worth.  With such places a stockyard's
   --  ordinary places (its yard behind the fence) take nothing from the band: whoever brings a load
   --  to the stockyard puts it on the staging, and the stockman carries it on from there, to the
   --  place fitted out for it or, where none has room, to the yard (what lies on the staging is
   --  not where it belongs, as what lay in a place before it was fitted out is not: Go_Sort); what
   --  the stockman carries it puts in a fitted place or on its stockyard's own ground, never out on
   --  a stockpile.  Anyone still takes from any place, and porters still pour water into the
   --  barrels (taking out is the next piece).  And the storehouse begun from now on stands
   --  Castle.Buildings.Store_Yard_B (4.5 m) back from its path, as it did before 2026-11-21, unless
   --  told its size (Set_Store_Size).  A storehouse keeps the places it was fitted out with: one of
   --  a save of before has none on its staging and is used as it was.  Set_Staging (False),
   --  --no-staging: no such places, its staging 1.5 m, as before.  Not saved (a place's fitting is,
   --  as ever).  First values of mine: the 4.5 m, a place's own worth.
   procedure Set_Staging (On : Boolean);
   function Staging_Places return Boolean;
   function Staging_Loads return Natural;      --  loads the stockman has taken up off the staging (a measure, not saved)
   function Staging_Brought return Natural;    --  loads the band has set out to put on a staging place (likewise),
   function Yard_Brought return Natural;       --  and on any other place of a stockyard's but a water barrel: what
                                               --  the rule is for (with it, none)
   --  (Measures, not saved, for his sixth step of 2026-11-28, "The stockyard is the state change for how serfs
   --  depend on the logistics network, before that they can transport on their own, after that they rely on the
   --  stockhands for goods": while the storehouse stands, the times anyone but the stockman and a stockhand
   --  set out to take a thing from a store, by what for (Take_Use 1 .. Take_Uses, named by Take_Use_Name; the
   --  last two are eating it raw, and a ladder for a house's roof, apart from the house's wood, straw and
   --  stone) and by where it lay.)
   type Take_Place is (In_Stockyard, On_Staging, On_Stockpile);
   function Take_Uses return Positive;
   function Take_Use_Name (U : Positive) return String;
   function Band_Takes (U : Positive; From : Take_Place) return Natural;
   --  **The stockyard is the state change: the camp's goods** (the first piece of that step, 2026-12-07, stage
   --  6c; with it his "the serfs don't enter into the stockyard/storehouse to get resources, the stockman does
   --  that" of the same day).  While the storehouse stands and the band has a stockman or a stockhand living,
   --  nobody else takes from a stockyard's places (its staging among them) what is for the pot or the fire:
   --  the cook passes them over, and takes from a stockpile, gathers for the pot itself and breaks sticks for
   --  a dead fire as ever.  The stockman and the stockhands bring it: one of them with empty hands, before its
   --  other work (a stockhand after its round with the horses), takes what the cook would have taken next,
   --  from the nearest place that has it, and carries it to the camp: a log when the fire's stack is under two
   --  (in winter before anything), the pot's next ingredient when there is cooking to do, a log when the seats
   --  are laid and the stack is not full; one of them at a time for the fire and one for the pot (nobody sets
   --  out for what somebody is already on the way with).  Everything else the band takes there (for a hovel
   --  being built, a bed, the storehouse's fittings, the stable, to eat raw) it takes as before: the next
   --  pieces.  Set_Rely (False), --no-rely: anyone takes from any place, as before.  Not saved: nothing is
   --  kept but what each is doing.
   procedure Set_Rely (On : Boolean);
   function Rely return Boolean;
   function Camp_Brought return Natural;       --  (a measure, not saved: times the stockman or a stockhand set out
                                               --  to take something for the camp)
   --  **The stockyard the state change: a hovel being built** (the second piece, 2026-12-08, on his "go on").
   --  While the storehouse stands and the band has a stockman or a stockhand living, a builder takes no wood,
   --  straw or stone for its house from a stockyard's places (a ladder, and a log to make one of, it takes as
   --  before; and anything off a stockpile).  A cart's worth, Deliver_Least loads or more, a stockhand takes
   --  to the hovel by cart as before (Set_Deliveries).  What a cart is not worth, or no cart can take now
   --  (no stable built, no stockhand, the first stockhand lately without a cart's way, no empty cart in the
   --  stable's yard, or the house not a hovel), the stockman or a stockhand with empty hands, after the camp's, carries to a house somebody is
   --  building (one nobody has begun gets nothing by hand), a
   --  load at a time (one of them on the way at a time), what the house lays next before its other kinds,
   --  and puts it down before its door (House_Drop), where a cart's loads are put: it is the site's from
   --  then.  The builder with nothing lying there meanwhile waits where it is for what is coming
   --  (Why Stock_Coming: "waiting for the stockman to bring ..."); with nothing in the stockyard that building
   --  may take it goes on as the forester it is, as before.  Set_Rely_Build (False), --no-rely-build: the
   --  builder takes for itself, as before; and Set_Rely (False) is all the pieces off.  Not saved.
   procedure Set_Rely_Build (On : Boolean);
   function Rely_Build return Boolean;
   function Door_Brought return Natural;       --  (measures, not saved: times one of them set out to take a load for
   function Door_Put return Natural;           --  a house by hand, and loads so put down before a door)
   --  **The stockyard the state change: a bed's straw** (the same piece).  While the storehouse stands (and a
   --  stockman or a stockhand lives), nobody takes straw for its own bed from a stockyard's places: with straw
   --  there that a bed may have, the stockman or a stockhand takes a bed's worth, carries it to where that
   --  one sleeps and lays the bed there (one bed on the way at a time); the one whose bed it is cuts none
   --  meanwhile and takes none.  With none in the stockyard it takes from a stockpile or cuts its own, as
   --  before.  The stockman's and the stockhands' own beds they make themselves.  Set_Rely_Beds (False),
   --  --no-rely-beds: as before.  Not saved.
   procedure Set_Rely_Beds (On : Boolean);
   function Rely_Beds return Boolean;
   function Bedding_Brought return Natural;    --  (measures, not saved: times one of them set out with straw for
   function Beds_Laid return Natural;          --  another's bed, and beds so made)
   --  **The stockyard the state change: the stable** (the third piece, 2026-12-08).  While the storehouse
   --  stands (and a stockman or a stockhand lives), nobody else takes from a stockyard's places a log or
   --  straw for the stable being built, stone for its banks' walls, or straw for the horses.  The stockman or
   --  a stockhand with empty hands, after the camp's and a house's, takes what the stable is short of (a
   --  log, a load of straw; once it stands, stone for its walls) and carries it there as anyone with such a
   --  load does (Go_Pen: laid by its own hands, or put down at the building for whoever lays it); and the
   --  horses' straw to its place at the stable (Go_Manger).  The band lays what lies there as before, takes
   --  for it from a stockpile as before, and prises its walls' stone off a boulder as before.
   --  Set_Rely_Stable (False), --no-rely-stable: anyone takes for it from the stockyard, as before.  Not saved.
   procedure Set_Rely_Stable (On : Boolean);
   function Rely_Stable return Boolean;
   function Stable_Brought return Natural;     --  (measures, not saved: times one of them set out to take something
   function Fodder_Brought return Natural;     --  for the stable's building or walls, and straw for the horses)
   --  **The stockyard the state change: a load handed over** (the sixth piece, 2026-12-08, on his word of
   --  that day: "yes they deliver everything that can be delivered").  What was still fetched from a
   --  stockyard's places by whoever needed it is taken out by the stockman or a stockhand and handed to the
   --  one who waits for it; three rules, a switch each.  Each holds while the storehouse stands and a
   --  stockman or a stockhand lives that has not lately found no way with such a load (ten minutes: with
   --  none, nothing is shut); the one who waits does so only while one of them is up (not gone to bed) and
   --  the thing lies in the stockyard or is on its way, and otherwise does as before but for the
   --  stockyard.  A stockpile is anyone's to take from, as ever (his word of that day: "Of course, the
   --  serfs can fend for themselves if they need to").  One bringer on the way at a time for each rule.
   --  Nothing saved but the three uses and the three reasons, on the ends of their lists.
   --  **The carpenter's log** (Set_Rely_Fit; --no-rely-fit: it takes it itself, as before).  The carpenter
   --  with a shelf or a barrel to make and no log goes to that fitting's place and waits there (Why
   --  Log_Coming); the stockman or a stockhand, after the camp's, a house's, the stable's, a bed's and a
   --  ladder, takes a log and carries it to the carpenter; handed over, it is the carpenter's as one it
   --  took itself.
   --  **A roof's ladder** (Set_Rely_Ladder; --no-rely-ladder).  A builder whose roof is next with no
   --  ladder at its house still goes for one left standing at a hovel that is built; it takes no stored
   --  ladder and no log for one from the stockyard: it waits where it is (Why Ladder_Coming), and the
   --  stored ladder, or with none a log, is carried to it; the ladder it stands under the eave, the log it
   --  makes a ladder of where it stands, as it did at the stockpile.  With neither in the stockyard it
   --  fells for the log, or thatches from the ground, as before.
   --  **Raw food** (Set_Rely_Food; --no-rely-food).  Somebody hungry with no stew to be had still eats
   --  off a stockpile; from a stockyard's places it takes nothing: it goes to the camp (within Meal_Near_M
   --  of the fire) and waits (Why Meal_Coming), and the stockman or a stockhand, before anything else,
   --  takes what those who wait will eat (as much as it can carry, of the first kind there is) and hands
   --  each within reach its share; what is over is stored.  It waits only while it is not starving
   --  (Very_Hungry): then it fends for itself as before, and one starving with nothing to gather (or in
   --  winter) takes from the stockyard itself as before (a first value: the band is not starved by a
   --  rule).  The stockman and the stockhands take their own food themselves.
   procedure Set_Rely_Fit (On : Boolean);
   function Rely_Fit return Boolean;
   procedure Set_Rely_Ladder (On : Boolean);
   function Rely_Ladder return Boolean;
   procedure Set_Rely_Food (On : Boolean);
   function Rely_Food return Boolean;
   --  (measures, not saved; Which: 1 the carpenter's log, 2 a roof's ladder or its log, 3 raw food: times
   --  one of them set out to take such a load, and times one was handed to somebody)
   function Given_Brought (Which : Positive) return Natural;
   function Given_Handed (Which : Positive) return Natural;
   Give_Near_M  : constant := 1.5;    --  the carpenter waits within this of its fitting's place
   Give_Reach_M : constant := 3.0;    --  a load is handed to those who wait within this of the bringer
   Give_Wait_S  : constant := 3.0;    --  colony seconds between two looks of one who waits
   Meal_Near_M  : constant := 6.0;    --  the hungry wait within this of the fire
   Shelf_Places   : constant := 3;          --  a shelf along each long wall, 3 m
   Water_Barrels  : constant := 2;
   Cover_Holds    : constant := 3;          --  times a place's own, under a covering
   Shelf_Hides    : constant := 6;          --  hides a shelf's place holds (two to a board, three boards)
   Barrel_Meat_Lb : constant := 60;
   Barrel_Pails   : constant := 12;         --  pails of water (Carry_Limit (Water): two to a porter)

   type Cell_View is record
      Centre : Vec3;
      Kind   : Item_Kind;
      Count  : Natural;
      Fresh_Lb : Natural;   --  fresh part of the meat on this place, if any
      For_Sowing : Boolean; --  a farmstead keeps this sack for its fields
      Turn   : Float;       --  the way its lot lies (radians): what is put there lies the same way
      Overflow : Boolean;   --  one of its stockpile's overflow places
      Closed : Boolean;     --  a place no more: the storehouse's ground (what is on it is taken away)
      Fit    : Fitting;     --  what it is fitted out as (Ground: an ordinary place)
      Made   : Boolean;     --  its shelf or barrel stands (the carpenter's)
      Second : Boolean;     --  a barrel's place: a second barrel stands on the first (Set_Store_Stacks)
      Wall   : Vec3;        --  a shelf's or a leaning ladder's wall: the point on it nearest the place's
                            --  middle, at the floor's or the ground's height
   end record;
   function Cell_At (K : Positive) return Cell_View;
   subtype Stack_Bed is Castle.Piles.Bed;
   --  Clear ground inside the metre, allowing for the back fence and
   --  posts of an open shed. Shared by stock drawings and hand targets.
   function Stack_At (K : Positive) return Stack_Bed;
   function Place_Limit (K : Positive; Kind : Item_Kind) return Natural;   --  the most place K holds of Kind

   --  **Food and full barrels stacked in the storehouse** (John, 2026-11-21: "Allow food and full
   --  barrels to be stacked in the storehouse").  A place on the storehouse's floor holds its
   --  baskets of food (berries, apples, vegetables, grain) Floor_Stack high: that many times a
   --  place's own.  A barrel's place takes a second barrel on the first once that one is full:
   --  the carpenter makes it there (a log and a barrel's work, after the shelves and the first
   --  barrels), and the place holds Barrel_Stack barrels' worth from then on; the lower one is
   --  shut.  How high are first values of mine, his calls.  Nothing else changes: the stockman
   --  puts a load in the nearest place that keeps it, as before, so with a higher place the food
   --  stands in fewer of them.  Set_Store_Stacks (False), --no-store-stacks: a place its own, one
   --  barrel to a place, as before 2026-11-21 (a second barrel that stands, stands).  Not saved;
   --  a second barrel is (2 in its place's byte for its barrel: blob 44 still).
   Floor_Stack  : constant := 3;
   Barrel_Stack : constant := 2;
   procedure Set_Store_Stacks (On : Boolean);
   function Store_Stacks return Boolean;

   --  **The stockyard's stair in a corner of the zone** (John, 2026-11-21: "The path level at one
   --  corner is great, move the stair to the opposite corner instead of the center, if a stair is
   --  to be had it's to be at the corner of the zone"; and, when that had been read of the square:
   --  "I was talking about the stockyard having the stair in the corner rather than the middle").
   --  A stockyard's way in from its path was the middle of its storehouse's front, two metres
   --  wide, across the staging, with a stair wherever the path lay more than a block off the
   --  floor there; the storehouse's doors are in its ends.  Now:
   --    * **The floor's level is chosen as it was**, by the land under the stockyard and by the
   --      path at the middle of its front, so the same places take a stockyard, at the same level.
   --    * **A stockyard that would have no steps at that middle is as it was**: its way in there.
   --    * **One that would have steps there has its way in at an end of its front instead, in a
   --      corner of the zone**: two metres wide, a block column in from the side's rim (the rim,
   --      walled where the land beside it stands over or under, is the stair's outer flank), a
   --      block a step from the path's edge inward, as many steps as there are blocks between the
   --      path and the floor at that end (two to eight), a landing at its foot.  Beside the
   --      storehouse's end no wall stands across it, so a flight longer than the staging is deep
   --      runs on past the line of the front wall.  The middle of the front is then rim like the
   --      rest of it: a wall of stone where the path lies more than a block off the floor.
   --    * **Which end.**  Where the path comes in level at one end (within a block of the floor
   --      there) and the other end takes a stair: the other, the opposite corner.  With a bank at
   --      both ends: the lower (of two as high the end nearer the homestake by a metre or more,
   --      else the end its design counts from: mine).  Where one end only takes a stair, that one.
   --      **Where an end is level and no end takes a stair, there is none**: the way in is the
   --      level end.  Where neither end is level or takes one (its path does not reach them, or
   --      lies over two metres off at both, or the flight has no room), the way and its stair stay
   --      at the middle.
   --    * Its ground is dug down the stair from the path and outward over the floor from the
   --      stair's foot, as ever; the lord's cart is brought before the storehouse's front where it
   --      was, and the ladder stood where it was.
   --  Only of a stockyard that is levelled (Set_Yard_Level): with that off a storehouse's ground is
   --  its own pad and the yard before its front, and its way in stays at the middle of its front.
   --  A storehouse keeps the way it was begun with (Castle.Buildings.House.Way_End, in two more
   --  values of its byte of blob 41: no new version; a blob of before reads as the middle).
   --  Set_Yard_Stair_Corner (False), --yard-stair-middle: at the middle, as it was.  Not saved.
   procedure Set_Yard_Stair_Corner (On : Boolean);
   function Yard_Stair_Corner return Boolean;

   --  **A stockyard's floor at its path's level at the lower corner of its front** (John,
   --  2026-11-22: "Set the floors level of the stockyard to the path level at the lower corner, the
   --  higher corner along the path gets the stairs", and "After 2m no stair built"; in answer to the
   --  calls of the rule above).  Of a stockyard that is levelled, its stair in a corner of the zone,
   --  whose path runs beside both corners of its front (one put down whole fronts its own path for
   --  all its length):
   --    * **Its floor lies at the level of the path at the lower of its front's two corners**, so
   --      that the path comes in level there, whatever the land does under the rest of it.  (It was
   --      chosen from the land under the stockyard, the highest level at which what is dug off
   --      fills its hollows, and held within three steps of the path at the middle of its front: a
   --      stockyard whose land lies further under its path than that was refused, and is taken now.
   --      A floor can stand over the land it was chosen on now, filled and held up by its walls,
   --      which no pad did before.)  Of two corners as low, the one nearer the homestake by a metre
   --      or more, else the end its design counts from.
   --    * **The stair stands at the other corner, the higher one along the path**, where the path
   --      lies two to eight blocks over the floor there: the way in is that end, down from the path.
   --    * **Over eight blocks, two metres, there is no stair**: the way in is the level corner.
   --    * Where the path lies within a block of the floor at the higher corner too, and at the
   --      middle of the storehouse's front, there is no stair and the way in is across the staging
   --      at that middle, as it always was on level ground; with a hump or a dip at the middle
   --      alone, the level corner.
   --  The path's level is read from the path's own nearest block column beside the way's two
   --  metres there, the middle one of them (its top where it is laid, the land on its line where it
   --  is still to lay), when the storehouse is begun, once: the floor's level and the row its way
   --  meets the path at are kept with it, as ever.  Where the path does not run beside both corners
   --  (a stockyard zoned between two corners beside a path that ends short of one), the floor and
   --  the way are judged as before.
   --  Set_Yard_Floor_Low (False), --yard-floor-by-land: the floor chosen from the land, its stair in
   --  a corner as the rule above alone puts it.  Not saved; nothing new is kept.
   procedure Set_Yard_Floor_Low (On : Boolean);
   function Yard_Floor_Low return Boolean;

   --  The stockman (John: "we upgrade a serf to manage the stockhouse, who
   --  will organize the stockpile"): when the storehouse stands, the living
   --  porter with the most portering is made its stockman, and another when
   --  it dies or is given other work (none while there is no porter).  With
   --  its hands empty, before a porter's work: a load out of the overflow
   --  into the stockpile; the lord's cart to the storehouse's front and its
   --  salt carried in, a sack at a time ("Stockman can bring the cart to the
   --  front of the storehouse, and unload all the salt into the
   --  storehouse"); then what lies in the yard's places that a place fitted
   --  out is for, a load at a time: baskets and salt into the storehouse,
   --  hides onto the shelves, meat into the barrels, wood, straw and stone
   --  under the coverings, ladders against the wall ("the ladders can be
   --  leaned up against the storehouse when not in use").  Whatever it
   --  carries goes to a place fitted out for it first.  Set_Stockman
   --  (False), --no-stockman: nobody is, and the places fitted out fill
   --  with water alone.  Saved.
   procedure Set_Stockman (On : Boolean);
   function Stockman_On return Boolean;
   function Stockman return Natural;            --  the member (0: none)
   function Cart_At_Storehouse return Boolean;  --  the lord's cart stands in the storehouse's staging, clear of its door
   --  (for the tools: there is a place before the storehouse's front that takes the lord's cart, as the
   --  ground lies now: Cart_Front.  False with no storehouse standing.)
   function Cart_Place_By_Storehouse return Boolean;
   --  **The cart's place before the storehouse is looked for** (2026-11-21).  It was one place: across
   --  the staging, hard by the way in, on the wider side of the yard; where its bed did not fit there
   --  (a bank beside it, a stair, the storehouse's own blocks at 45 degrees) the cart was never
   --  brought and its salt stayed in it: at four of nine test stockyards.  Now, where that place does
   --  not take it: along the front (which a staging of a metre and a half has room for), the other
   --  side of the way in, and further from the way a metre at a time; the first that fits.
   --  Set_Cart_Search (False), --one-cart-place: the one place, as it was.  Not saved.
   procedure Set_Cart_Search (On : Boolean);
   function Cart_Search return Boolean;

   --  The carpenter ("a carpenter will also come about from the builders,
   --  and a serf can take a builders spot"): when the storehouse stands, its
   --  builder (else the forester with the most building) is made the
   --  carpenter, and another forester when it dies or is given other work.
   --  It builds no house, so its place among the builders is another's.
   --  With its hands empty it takes a log from the stores (as a builder
   --  does: Free_For_Building) to the next shelf or barrel not yet made,
   --  the shelves first, and makes it there (Shelf_S, Barrel_S of work);
   --  with all made, it is a forester.  Set_Carpenter (False),
   --  --no-carpenter: none, and no shelf or barrel is made.  Saved.
   --  (Since 2026-12-09 what it brings, how many and these times are read by the colony from
   --  Castle.Recipes.Fittings, made from the fitting's recipe in his design document: wood is the
   --  row's; a log each and the times here are the build's own, the times named there.)
   Shelf_S  : constant := 60.0;            --  colony seconds of work: a game hour a shelf's place
   Barrel_S : constant := 120.0;           --  and two a barrel
   procedure Set_Carpenter (On : Boolean);
   function Carpenter_On return Boolean;
   function Carpenter return Natural;           --  the member (0: none)
   --  **The carpenter is left out of the builders** (found 2026-12-01, measuring his "hunger buffer" of that day:
   --  in the played game with two stockhands and a second housing line, with the buffer tried, its three hovels
   --  never had a builder).  A house nobody builds is
   --  taken by the best at building of the foresters with no house to build (Think_House's Best_Free_Builder).
   --  The carpenter, a forester with no house that builds none, was counted among them: a forester less good at
   --  building than it took no such house, and once it was as good as the best of them (its joinery practises
   --  building a little) nobody took a new house at all.  It is not counted now.  Set_Carpenter_Aside (False),
   --  --no-carpenter-aside: counted, as before.  Saved (blob 67).
   procedure Set_Carpenter_Aside (On : Boolean);
   function Carpenter_Aside return Boolean;

   --  Water ("porters can also begin bringing water to stockhouse"): once
   --  a water barrel stands, a porter with nothing else asked of it goes to
   --  the nearest water for two pails and pours them in, until the water
   --  barrels are full. The first household cask comes first when dry. Set_Water (False),
   --  --no-water: none is fetched.  Saved.
   procedure Set_Water (On : Boolean);
   function Water_On return Boolean;

   --  A retinue brings a single empty cask for drinking water.
   --  --no-drinking keeps the older household opening.
   procedure Set_Drinking (On : Boolean);
   Cups_Per_Pail : constant := 12;
   function Drinking_Water return Boolean;
   function Pails_Drawn return Natural;
   function Cups_Served (Cell : Positive) return Natural;
   function Drinks_Of (I : Positive) return Natural;
   function Thirsty (I : Positive) return Boolean;
   function Drink_Phase (I : Positive) return Float;   --  0 .. 1 at the cask, -1 otherwise

   --  Grass in the air (John, 2026-11-17: "Grass in the air issue when
   --  compacting ground, grass is visible, not attached to the ground in
   --  places. Even before compacting. Investigate."): long grass two
   --  blocks high had its lower block cut, and the upper left standing on
   --  air, wherever only the block over the ground was cut: a stockpile's
   --  places cleared when it is zoned, a path laid, a yard's ground beaten,
   --  and a porter cutting straw (the block it found, often the lower).
   --  The first three now cut the whole of a plant (Cut_Plants), which
   --  moves no run; a porter cuts the top block of a tuft first
   --  (Set_Top_Cut), which moves the runs a porter cuts straw in (which
   --  block is left for the next cut).  Set_Top_Cut (False), --no-top-cut:
   --  the block found, as before.  Saved with the colony.
   procedure Set_Top_Cut (On : Boolean);
   function Top_Cut return Boolean;

   --  For measuring what a full stockpile costs (colony_run --store-stats;
   --  not saved, and nothing is decided by it): the colony seconds the
   --  living have stood with a load and nowhere to put it (Holding_S), and
   --  with empty hands for want of room for what they would bring in
   --  (Roomless_S), since the colony was founded or loaded; the clock
   --  (hours, as Advance is given it) when a load first found no place
   --  (below 0: never); loads sent to an overflow place; and the most
   --  overflow places holding something at once (looked at once a second).
   type Per_Kind_Seconds is array (Item_Kind) of Float;
   type Store_Stats is record
      Holding_S, Roomless_S : Float := 0.0;
      First_Full : Long_Float := -1.0;
      Overflow_Loads, Overflow_Most : Natural := 0;
      Overflow_Moves : Natural := 0;   --  loads taken out of the overflow to be put in the stockpile
      Busy_S : Float := 0.0;           --  colony seconds the overflow held something (nothing brought in)
      Holding_Of : Per_Kind_Seconds := [others => 0.0];   --  Holding_S, by what was held
   end record;
   function Store_Counts return Store_Stats;

   ------------------------------------------------------- bushes

   Regrow_Days   : constant := 6.0;
   Pick_S        : constant := 1.5;    --  seconds a handful
   Work_Radius_M : constant := 60.0;   --  how far from the stake work is looked for
   function Bush_Count return Natural;                 --  bushes (one across a stack edge is one)
   function Bush_Slots return Natural;                 --  K in 1 .. Bush_Slots for the ones below
   function Bush_Alive (K : Positive) return Boolean;  --  false: joined into another
   function Ripe_Bushes return Natural;
   --  Historic replays removed only branches in a worker's way.
   procedure Set_Whole_Bushes (On : Boolean);
   function Berries_Left return Natural;   --  handfuls on every known bush
   function Bush_Centre (K : Positive) return Vec3;
   function Bush_Radius (K : Positive) return Float;
   function Bush_Ripe (K : Positive) return Natural;
   function Bush_Reserved_By (K : Positive) return Natural;   --  0: nobody
   --  A bush takes as many pickers at once as it has basketfuls of ripe
   --  berries on it (a basket is Carry_Limit (Berries); one picker at the
   --  least).  Until 2026-11-18 a bush was one gatherer's while it picked
   --  there, and the rest of a band of eight stood by a bush of a hundred
   --  handfuls with "nothing to gather in reach" (John, 2026-11-17:
   --  "Gatherers can't find berries even when they are close").
   --  Set_Bush_Sharing (False), --one-to-a-bush: one, as before.  Saved.
   procedure Set_Bush_Sharing (On : Boolean);
   function Bush_Sharing return Boolean;
   procedure Index_All;
   --  Look through every loaded stack in reach of the stake for bushes now
   --  (otherwise a few stacks a step, nearest first).

   ------------------------------------------------------- gathering: what, and how far

   --  Gatherers pick berries off bushes, pull wild vegetables (a plant
   --  each, Castle.Blocks.Wild_Vegetables) and, from summer's tenth day to
   --  the end of autumn (Apples_From_Day .. Apples_To_Day), pick apples off
   --  apple trees.  What a gatherer goes for is one score: the way there,
   --  and half the way from the stake, over its pull.  Berries pull 1,
   --  apples Apple_Pull (fruit last).  Vegetables, the cook's best greens,
   --  pull Veg_Pull (a little further is worth it); half as much again when
   --  the band has less than a day's food stored (none of that at two
   --  days), and up to twice that again as the vegetables in store fall
   --  short of their reserve.  Their reach grows the same way, from
   --  Work_Radius_M by up to 10 m for each, to Forage_Reach_M at most.  With
   --  no vegetables in store at all a gatherer goes for nothing else while
   --  there are any in reach.  A basket part full is filled with the same.
   --  A vegetable pulled grows back in Veg_Regrow_Days (not in winter); an
   --  apple tree bears about Apple_Yield apples a year.
   Veg_Pull        : constant := 1.3;
   Apple_Pull      : constant := 0.9;
   Forage_Reach_M  : constant := 80.0;
   Veg_Regrow_Days : constant := 10.0;
   Apples_From_Day : constant := 25.0;
   Apples_To_Day   : constant := 45.0;
   Apple_Yield     : constant := 40;
   function Apples_Left return Natural;     --  on the apple trees in reach, now (0 out of season)
   function Vegetables_Pulled return Natural;   --  all told

   ------------------------------------------------------- trees and logs

   function Chop_S (T : Tree_Info) return Float;   --  seconds of chopping to fell it
   function Logs_Of (T : Tree_Info) return Positive;   --  logs it comes down as
   function Tree_Count return Natural;
   function Tree_At (K : Positive) return Tree_Info;
   function Tree_Base (K : Positive) return Vec3;      --  the middle of the trunk, on the ground
   function Tree_Down (K : Positive) return Boolean;
   function Tree_Reserved_By (K : Positive) return Natural;
   function Trees_Felled return Natural;
   --  How far the foresters go for a tree (John, 2026-11-19: "Still having
   --  issues with the foresters not finding trees in range").  A felled
   --  tree does not grow back, so the trees within Work_Radius_M of the
   --  stake are used up as the band builds (at the reference site, a band
   --  of thirteen with housing and a storehouse: none left by the hundred
   --  and thirtieth day, 189 standing 60 to 80 m off, and no log in the
   --  stores from then on), and a stake on open land has few to begin with.
   --  So a forester with no tree left to fell that near that it can get to
   --  looks a ring further (Reach_Step_M), and another, as far as
   --  Fell_Reach_Max_M from the stake: Fell_Reach_M is how far the foresters
   --  look now (Work_Radius_M until one has looked further; it never comes
   --  back in: nothing grows back).  A tree somebody else is felling is no
   --  reason to look further.  A tree there is no way to (across a river)
   --  is asked of the walking map's pieces of ground alone and then left
   --  untried by everyone for Tree_No_Way_S, so a wood out of reach costs
   --  a look a tree and nobody stands trying it; and one that can be got
   --  to only by a long way round (Fell_Budget) is left the same way, for
   --  Tree_Round_S: a forester does not walk 330 m round by a ford for a
   --  tree 70 m off.  The colony's ground reaches as far
   --  (Ground_Reach_M).  A designated, level yard with a place for wood
   --  gives priority to the trees within Yard_Wood_M of its ground, up
   --  to Fell_Reach_Max_M from the stake. Compare the way there and half
   --  the way back to the yard, or to the stake for the usual search.
   --  Set_Wood_Reach (False), --no-wood-reach:
   --  no further than the work radius, as it was.  Saved with the colony.
   Fell_Reach_Max_M : constant := 250.0;      --  (John, 2026-11-19: "Let workers go 250m for resources, wood is a
                                              --  vital resource"; it was 124 m, a first value of mine)
   Tree_No_Way_S    : constant := 1_440;        --  colony seconds a tree no forester could get to is left untried
   Fell_Tries       : constant := 32;         --  trees a forester asks its way to in one thought, at the most
   Ask_Tries        : constant := 16;         --  bushes, or places to fetch from, a gatherer or a porter asks its
                                              --  way to in one thought (Set_Ways_Told)
   Fell_Budget      : constant := 4_000;      --  floors a search for the way to a tree may look at, and
   Fell_Budget_M    : constant := 300.0;      --  this many more for each metre it stands off (measured: a
                                              --  straight way of 125 to 145 m took 100 to 205 a metre, one
                                              --  round by a ford 570 and more)
   Tree_Round_S     : constant := 14_400;     --  colony seconds a tree with only a long way round is left untried
                                              --  (ten days: such a search is dear, 40 ms for a tree 250 m off)
   Fell_Round_Tries : constant := 2;          --  such trees found in one thought, at the most
   procedure Set_Wood_Reach (On : Boolean);
   function Wood_Reach_On return Boolean;
   function Fell_Reach_M return Float;
   --  The same for what gatherers and porters bring (John, 2026-11-19: "Let
   --  workers go 250m for resources"): a gatherer that finds nothing to
   --  gather in reach (no ripe bush, no apples, no vegetables: not when the
   --  bushes are only taken, or it is winter, or the stores have no room),
   --  and a porter that finds none of what it is sent for, looks a ring
   --  further the next time, to Fell_Reach_Max_M at the most:
   --  Food_Reach_M and Haul_Reach_M are how far each looks now.  Neither
   --  comes back in.  Bushes are looked for as far as the gatherers look
   --  (they were looked for no further than Forage_Reach_M).  One whose
   --  nearest is out of reach across water does not look past it yet (the
   --  foresters do).  The same switch (Set_Wood_Reach).  Saved (blob 35).
   function Food_Reach_M return Float;
   function Haul_Reach_M return Float;
   procedure Set_Wood_From (Metres : Float);
   --  For measurements and the checks, as Set_Stone_From is: the foresters
   --  leave alone any tree nearer the stake than this, as if the nearest
   --  wood stood that far off (0, the default: none is left).  Saved.
   function Trees_Left_Untried return Natural;   --  standing trees no forester tries now (no way, or a long way round)
   type Pile_View is record
      Centre : Vec3;
      Turn   : Float;      --  the way the logs lie (radians)
      Count  : Natural;
      Owner  : Natural;    --  the forester who felled it (0: nobody's)
   end record;
   function Pile_Count return Natural;
   function Pile_At (K : Positive) return Pile_View;
   procedure Set_Clear_Timber (On : Boolean);
   --  Send free woodcutters ahead of site work. A log already being
   --  carried to a temporary stack finishes its trip either way.
   function Logs_Lying return Natural;                 --  in every pile, not yet carried off

   ------------------------------------------------------- standing orders

   procedure Set_Protect_Apples (On : Boolean);   --  apple trees are never felled (default on)
   function Protect_Apples return Boolean;
   procedure Set_Wood_Reserve (Logs : Natural);
   --  The surplus of logs to keep (Set_Reserve (Wood, Logs)).  Before the
   --  demand chain, and with it off, 0 was no limit.
   function Wood_Reserve return Natural;
   function Wood_Total return Natural;

   type Per_Kind is array (Item_Kind) of Natural;
   Default_Reserve : constant Per_Kind := [Wood => 20, Straw => 20, Meat => 20, Vegetables => 40, others => 0];
   procedure Set_Reserve (K : Item_Kind; N : Natural);
   --  A surplus to keep in store, on top of what is used: the order's row
   --  of the demand table (see demand).  Counted with what is carried and
   --  on its way (a carcass lying or carried counts its meat; logs lying
   --  count).  Vegetables: below it gatherers also go further for them (see
   --  gathering).  Wood: Set_Wood_Reserve is the same.
   function Reserve_Of (K : Item_Kind) return Natural;
   function Have (K : Item_Kind) return Natural;   --  stored and carried

   --  What is wanted for a use: porters fetch stone, after straw, until
   --  the colony has as much as is wanted.  A colony starts wanting
   --  Stone_Quota (for paving the paths, once there are masons); the work
   --  that uses it (paving) will ask for more with Want and take it away
   --  as it is used.
   Stone_Quota : constant := 20;
   procedure Want (K : Item_Kind; N : Natural);   --  N more of K wanted
   function Wanted_Of (K : Item_Kind) return Natural;

   --  Grain is a by-product of straw: a porter cutting straw cuts wild
   --  grain as readily as tall grass (the whole stalk, to the ground), and
   --  each plant of grain gives, with its sheaf of straw, Grain_Per_Plant
   --  handfuls of grain.  The grain rides home with the straw and goes into
   --  a stockpile cell of its own when the straw is put down (kept by the
   --  porter till there is room).  It is not eaten raw; the cook puts it in
   --  the pot after the vegetables, berries and apples are gone.
   Grain_Per_Plant : constant := 2;
   function Grain_Carried (I : Positive) return Natural;   --  with its straw

   Fetch_S : constant array (Item_Kind) of Float :=   --  seconds to get one
     [Straw => 0.8, Stone => 2.0, Water => 2.0, Vegetables => 2.5, Sticks => 20.0, others => 1.0];

   ------------------------------------------------------- needs: eating and sleeping

   --  Everyone eats and sleeps, on the game clock (the Hours Advance is
   --  given: a game minute to a colony second at the game's normal
   --  timescale).  Food is counted in points.  An adult eats Day_Food
   --  points a game day, a child 60 % of that, an elder 80 %.  Each holds
   --  Belly_Hours of food; once down to Hungry_At of it, at the next break
   --  in its work it eats.  Stew from the pot at the camp comes first (it
   --  takes a bowl and sits at the fire to eat it); without stew it eats
   --  raw: what it carries if that is food, else from the nearest stockpile
   --  cell of food, apples first, then berries, then vegetables (the cook's
   --  best greens are left to last).  What it will eat is set aside for it
   --  on the way.  Raw food fills a belly poorly (Raw_Food); the same food
   --  cooked into stew goes much further (Stew_Food).  Meat is never eaten
   --  raw.  At Very_Hungry it stops what it is doing to eat (never a load
   --  in its arms or a butchering: those are finished first).  With no food
   --  to be had it goes on working, hungry; once its belly is empty it is
   --  starving, and walks and works at Starving_Pace until it has eaten.
   --
   --  At night, from Bed_Hour (children an hour earlier, elders half an
   --  hour) to Wake_Hour, give or take a little for each, everyone puts
   --  down what it carries, eats supper unless it is nearly full
   --  (Supper_At), goes to its own place round the fire (round the stake
   --  while there is no camp) and sleeps.  Asleep, it gets hungry half as
   --  fast.
   Day_Food      : constant := 240;     --  points a game day, an adult (docs/systems/needs.md, "How it was tuned")
   Belly_Hours   : constant := 10.0;    --  hours of food it holds
   Hungry_At     : constant := 0.4;     --  of a full belly: eats at the next break
   Very_Hungry   : constant := 0.15;    --  stops work to eat (if there is food)
   Supper_At     : constant := 0.85;    --  at bedtime it eats first, below this
   Starving_Pace : constant := 0.6;     --  of its pace and work, with an empty belly
   Bed_Hour      : constant := 21.0;
   Wake_Hour     : constant := 5.5;
   Raw_Food  : constant array (Item_Kind) of Natural :=
     [Berries => 1, Vegetables => 3, Apples => 2, Ration_Bread => Day_Food / Portions_Per_Ration, others => 0];
   function Stew_Food (K : Item_Kind) return Natural;
   --  points an item gives, eaten raw / cooked into stew (meat's: a pound's,
   --  Pound_Stew, or with curing off a joint's, as in the table)
   Stew_Table : constant array (Item_Kind) of Natural :=
     [Meat => 30, Fish => 24, Vegetables => 8, Berries => 3, Apples => 5, Grain => 4, others => 0];
   --  **Slower to get hungry** (his words of 2026-11-30, answering the call on a hungry stockhand's empty trips:
   --  "decrease the amount of hunger over time").  A belly empties at Hunger_Rate of the rate it did:
   --  Belly_Hours / Hunger_Rate to empty awake (13 h 20 min), twice that asleep, and the band eats so much the
   --  less a day.  What the colony counts of the band's food is as before, in the food it ate then (Day_Food a
   --  day: a day's food never held back, the winter store's days, the days shown), so that the band goes further
   --  on what it has than they say.  Set_Slower_Hunger (False), --no-slower-hunger: as before.  Saved (blob 64).
   --  First value of mine: three quarters.
   Hunger_Rate : constant := 0.75;
   procedure Set_Slower_Hunger (On : Boolean);
   function Slower_Hunger return Boolean;
   --  **Stew more filling** (his words of 2026-11-30, with those above: "increase the amount of hunger recovered
   --  from eating cooked food").  A point of stew eaten fills a belly as Stew_Fill points of food (raw food as
   --  before): a bowl takes so much the less from the pot to fill it, and the pot goes further.  What the colony
   --  counts of the band's food is as before (above).  Set_Fuller_Stew (False), --no-fuller-stew: as before.
   --  Saved (blob 65).  First value of mine: one and a half.
   Stew_Fill : constant := 1.5;
   procedure Set_Fuller_Stew (On : Boolean);
   function Fuller_Stew return Boolean;
   --  **Eating ahead of hunger** (his words of 2026-12-01: "We need to add a hunger buffer or zone to serfs, so
   --  they aren't immediately hungry, they need to "think ahead", they need to be able to tell they are getting
   --  hungry, finish their task, and then take a break to eat before hunger interrupts their immediate task").
   --  A member that would be hungry (Hungry_At) within Eat_Ahead_H hours awake is getting hungry: at the next
   --  break in its work (what it has in its arms taken where it was going first, as ever) it goes for stew while
   --  the pot has any, before it takes up anything new.  Raw food it eats only once hungry, as before: at waking
   --  the pot is mostly empty until the cook's first pot of the day, and the band would eat its stores raw ahead
   --  of the stew (a trial: 158 meals eaten raw in 41 days, 114 as before, and on the band's second day, before
   --  any stew, someone very hungry at work four times).  Getting hungry, a stockhand sets out with no cart and goes on with one to no other
   --  stockpile or hovel (home with it, and it eats), and nobody begins prising stone off a boulder on a path.
   --  Hungry and very hungry are as before (what is shown and the mood, a stockhand's loading stopped, work left
   --  off at Very_Hungry).  Set_Eat_Ahead (False), --no-eat-ahead: as before.  Saved (blob 68).  First value of
   --  mine: two hours.
   Eat_Ahead_H : constant := 2.0;
   procedure Set_Eat_Ahead (On : Boolean);
   function Eat_Ahead return Boolean;

   --  Fending for itself: once its belly is down to Very_Hungry with no
   --  stew to be had, no food in the stockpiles and none in its hands, a
   --  member leaves its job and gathers for itself (what a gatherer would
   --  go for), eating it as soon as it has enough, and its own work waits.
   --  In winter, a member whose belly has been empty for Death_Hours dies
   --  of hunger (it lies where it fell).
   --
   --  Mood: each member's eases, over about Mood_Hours, toward how it is
   --  living: Mood_Stew fed on stew, Mood_Raw fed on raw food, Mood_Hungry
   --  hungry, Mood_Starving starving, nothing at all while it has to fend
   --  for itself; and starting to fend takes Mood_Fend off at once.  A
   --  death takes Mood_Grief off everyone.  The band's confidence in the
   --  player is the mean of the living's moods: that is what the player is
   --  shown, not each one's.
   Death_Hours   : constant := 48.0;
   Mood_Hours    : constant := 12.0;
   Mood_Stew     : constant := 0.8;
   Mood_Embers   : constant := 0.02;  --  asleep on straw beside a warm hearth
   Mood_Table    : constant := 0.02;  --  a small comfort when fed and warm
   Mood_Raw      : constant := 0.55;
   Mood_Hungry   : constant := 0.35;
   Mood_Starving : constant := 0.1;
   Mood_Fend     : constant := 0.1;
   Mood_Grief    : constant := 0.25;
   Mood_Start    : constant := 0.7;

   --  Winter.  Nothing is gathered in winter: the berries are gone and the
   --  roots lie under the snow (hunting goes on).  So the band lives on
   --  what it stored, and the winter store is the order for that: outside
   --  winter, Winter_Store days of the band's food are held back in the
   --  stockpiles, the kinds that keep first (grain, apples, meat, then
   --  vegetables and berries), and neither the cook nor anyone eating raw
   --  touches them; gatherers work as if that food were not there.  The
   --  store is built from surplus: a day's food (the pot and the stockpiles
   --  together) is never held, so ordering a store starves nobody.  Only
   --  someone starving who has found nothing to gather breaks into it.  In
   --  winter the hold lifts by itself.
   --
   --  The fire is kept in all day and night in winter (six logs a day), and
   --  the cook fills its stack before anything else.  Anyone asleep in
   --  winter away from a burning fire is cold: it gets hungry at the waking
   --  rate, not half, and its mood can rise no higher than Mood_Cold.
   Mood_Cold : constant := 0.3;
   --  Orders of preference, and the rest of the needs' tunables.
   type Kind_List is array (Positive range <>) of Item_Kind;
   Raw_Order    : constant Kind_List := [Ration_Bread, Apples, Berries, Vegetables]; --  ready to eat, first to last
   Greens_Order : constant Kind_List := [Vegetables, Berries, Apples, Grain]; --  the pot's greens: first to last
   Keep_Order   : constant Kind_List := [Grain, Apples, Meat, Vegetables, Berries];   --  held for winter: first to last
   Fetch_Order  : constant Kind_List := [Straw, Stone];                       --  what porters fetch, first things first
   Free_Day        : constant := 1.0;    --  days of food the winter store never holds back
   Eat_Base_S      : constant := 8.0;    --  seconds a meal takes, and
   Eat_Per_Point_S : constant := 0.25;   --  more for each point of food

   --  Fixed capacities (raise them with the population target of a phase).
   Max_Paths       : constant := 256;
   Max_Bushes      : constant := 4_096;
   Max_Bush_Blocks : constant := 160;    --  blocks to a bush
   Max_Trees       : constant := 8_000;   --  (4,096 until the foresters went 250 m; a tree's fail memo is
                                          --  8,192 and its number: under the piles' 16,384)
   Max_Piles       : constant := 512;    --  log piles
   Max_Carcasses   : constant := 32;
   Max_Arrows      : constant := 16;
   Max_Pulled      : constant := 4_096;  --  vegetables pulled, waiting to grow back
   Max_Zones       : constant := 256;    --  stockpiles and the camp
   Max_Zone_Runs   : constant := 32_768; --  the strips of ground all the zones are kept as
   Max_Plan_B      : constant := 400;    --  block columns each way a lot is worked out over (Max_Lot_M at any turn)
   Max_Plan_Runs   : constant := 8_192;  --  strips of ground to one lot
   Patch_Span      : constant := 9;      --  metres each way of the fire the camp's ground is made ready in (6 until
                                         --  2026-11-21, 7 until 2026-12-09: each wider square's floor, and a wall
                                         --  outside it, reach further; a square keeps the reach it was founded with)

   --  Keep a meat share of the next pot in the day's working food while the square is the first store.
   procedure Set_Camp_Provisions (On : Boolean);   --  take cooked food on lumber collections
   procedure Set_Corner_Meals (On : Boolean);
   procedure Set_Winter_Store (Days : Natural);   --  0 (the default): nothing held back
   function Winter_Store return Natural;
   function Winter_Hold_Lifted return Boolean;   --  order still in force, stored food free to use
   function Winter_Held (K : Item_Kind) return Natural;  --  across all stores, after outgoing loads
   function Store_Held_Days return Float;         --  held back now, in days of the band's food

   --  What the cook keeps for the pot (John, 2026-11-12: "rather than
   --  waiting for the cook to use the stockpile to cook food, the serfs
   --  were eating raw directly from the stockpile preventing food from
   --  being cooked, can the cook reserve food in the stockpile and only
   --  suprlus is availible to eat raw if no stew is present").  While the
   --  camp's hearth stands and the band has a living cook, a pot's fill of
   --  what is stored is the cook's (Cook_Keeps points as stew, whatever is
   --  in the pot already: the next pot's): fish and meat together for
   --  up to half, and for the rest greens in the cook's own order
   --  (Greens_Order), from what the winter store does not hold.  Nobody
   --  eating raw touches those greens: only what is over is eaten raw, and
   --  only with no stew to be had, as before.  Someone starving who has
   --  found nothing to gather breaks into them, as into the winter store
   --  (a serf won't let itself starve).  Before the hearth stands, and in a
   --  band with no cook, nothing is kept: there is nobody to cook it.  What
   --  a serf carries is its own to eat, as it was.  First values, his to
   --  tune: the size of it and who may break into it.
   Cook_Keeps : constant := 900;                  --  points as stew: a pot's fill (Pot_Points)
   --  A working farm supplies one basket of unreserved food grain
   --  ahead of the greens. Turn off to replay the old fruit-first order.
   procedure Set_Farm_Pots (On : Boolean);
   procedure Set_Cook_Hold (On : Boolean);        --  off: the stores as they were before the cook kept anything
   function Cook_Holds return Boolean;
   function Cook_Held (K : Item_Kind) return Natural;   --  of K, kept for the pot now
   function Cold (I : Positive) return Boolean;

   procedure Set_Source_Memos (On : Boolean);
   --  On (the default): what a search for the nearest straw, stone, water
   --  or wild vegetables found in a stack is kept until that stack's ground
   --  (or the ground just beside it) changes.  Off: every search reads the
   --  ground again, as it always did; the same places are found either way
   --  (for checks and for measuring).  Not saved.

   procedure Set_House_Memos (On : Boolean);
   --  On (the default): a house's blueprint is kept while it is the one
   --  being asked about, and a search for a lot that found none is not made
   --  again until a zone, a path or a house has changed.  Off: both are
   --  worked out every time, as if nothing were kept; the same houses come
   --  out either way (for checks and for measuring).  Not saved.

   procedure Set_Needs (On : Boolean);
   --  On (the default): the band eats and sleeps.  Off: nobody does (for
   --  checks of the work alone).  Saved with the colony.
   function Needs return Boolean;
   function Fed_Of (I : Positive) return Float;     --  0 (starving) .. 1 (full)
   function Hungry (I : Positive) return Boolean;   --  down to Hungry_At or below
   function Asleep (I : Positive) return Boolean;
   function Fending (I : Positive) return Boolean;
   function Mood_Of (I : Positive) return Float;    --  0 .. 1
   function Confidence return Float;                --  0 .. 1: the living's mean mood
   function Dead (I : Positive) return Boolean;
   function Living return Natural;
   function Deaths return Natural;                  --  all told
   function Eaten return Natural;                   --  food points eaten, all told
   function Food_Days return Float;
   --  The food stored and in the pot, in days of what the band eats (0 with
   --  no band): stew as it is, the rest as the cook would make it into stew
   --  while there is a cook and a camp, raw otherwise.

   ------------------------------------------------------- the camp and the cook

   --  The camp is a zone the player marks: a Camp_Size_M square with the
   --  fire in its middle, in a ring of fieldstones, and over it the iron
   --  pot the band brought with them, hung from a crossbar.  Seat logs go
   --  round the fire (Seat_Logs of them, two places each), and the band
   --  sleeps round it.  One camp to a colony.
   --
   --  It is built, not conjured (John, 2026-11-10: "the fire just doesn't
   --  magically appear, they build it, the current model comes into
   --  existent after they deliver stone and wood to build it ... they also
   --  need to prepare the ground, compacting the earth around the campfire
   --  grass disappears").  Zoning it marks where; then the band builds it,
   --  as its own need: anyone with empty hands and nothing more pressing
   --  (eating, sleeping) turns to it before its job.
   --    the ground   made ready a square metre at a time (Tamp_S a visit),
   --                 from the fire outward: what grows on the camp's
   --                 ground is cut, and within Hearth_Ground_M of the fire
   --                 (its floor) the ground is made level and the turf
   --                 trodden to bare earth
   --  Choose the level when marking the floor. Prefer ground where the
   --  high and low spots roughly balance, to limit the size of the banks.
   --  Each worker clears, cuts and fills a patch in place. Rock stays put.
   --  The fire and whatever stands on the floor follow the new surface.
   --    stone        Hearth_Stones for the ring: from the stockpile if it
   --                 holds any, else prised off the nearest boulder by
   --                 whoever goes for it
   --    wood         Hearth_Wood pieces for the crossbar: a log from the
   --                 stockpile, carried by one whose work logs are (the
   --                 cook, a forester); from anyone else, or with none
   --                 stored, an armful of deadwood from under the nearest
   --                 tree (never by a porter: porters carry no wood)
   --  With the ground ready and both delivered the hearth stands: the
   --  ring, the crossbar, and the pot with them (the pot is the band's own
   --  and needs no making).  The seat logs are laid as soon as there are
   --  logs in the stockpile, by the cook and by a forester, before anything
   --  else of their own: the hearth does not wait for them, nor they for
   --  the cook to have nothing else to do.  What
   --  the building still takes is asked of the stores as well (a zone's
   --  rows of the demand table), so porters and foresters bring it in.
   --  With the camp's labour off (Set_Labour) it stands the moment it
   --  is zoned, the grass on it cut, as it used to.
   --
   --  The cook keeps it.  First the fire.  A log on it burns Log_Hours;
   --  then the fire dies down for Die_Down_Hours more, its flames sinking
   --  to embers, and all that while a log put on it takes at once and it is
   --  away again: that is when it is restoked.  After that it is out.  It is
   --  tended by hand: nothing goes on it but what someone puts there.  The
   --  cook sees to it whenever it is wanted and there is not enough on it:
   --  for cooking (enough to see a pot through); for the night, from
   --  Stoke_Ahead_Hours before bedtime (enough that it burns, or at least
   --  glows, till waking: a log at bedtime lasts the night and leaves embers
   --  to restoke in the morning); and in winter, when it is kept in all day,
   --  as soon as it begins to die down.  A fire dying down still warms those
   --  asleep round it; it does not cook.  Logs come from the stockpile and
   --  are stacked by the fire (Fire_Stack), and the cook stokes it from the
   --  stack; with no logs stored it picks up an armful of dead sticks under
   --  the nearest tree instead (Sticks_Hours), for cooking only, so a band
   --  without a forester can still cook.  Then the pot: once the stew in it
   --  is down to Pot_Low, the cook fetches what to make more with from the
   --  stockpile, a load at a time: meat for up to half the pot, the rest
   --  vegetables, or berries when there are no vegetables, or apples after
   --  those; all meat or all greens when that is all there is.  It stirs
   --  it over the fire for Cook_Hours (at its work rate), and the pot holds
   --  Stew_Food points for each thing put in, a quarter more again for a pot
   --  of meat and greens together (Balanced_Bonus), and more or less by how
   --  good a cook it is (Pot_Yield_Of).  Once the fire has wood and the pot stew, it
   --  lays the seat logs (logs from the stockpile).  With nothing to cook
   --  it goes out gathering till there is.
   --
   --  Nobody need be told to cook: once there is a camp and something to
   --  cook, and nobody has ever been the cook, the best cook in the band
   --  takes it up on its own (Cooking_Of; the player can change it after).
   --
   --  (John, 2026-11-10: "fire life needs to be extended to about 8hours
   --  with a 3 hour diedown for restoking".  Before that, and still with the
   --  camp's labour off (Set_Labour), a log burnt Instant_Log_Hours and
   --  the fire took one off its stack by itself whenever it burnt out while
   --  it was wanted.)
   Camp_Size_M    : constant := 7.0;
   Hearth_Stones  : constant := 10;      --  fieldstones for the fire's ring
   Hearth_Wood    : constant := 3;       --  pieces of wood for the crossbar (two posts and the bar)
   Hearth_Ground_M : constant := 2.6;    --  the camp's floor: level, its turf cut off, this far round the fire
   Sod_Share      : constant := 2;       --  block columns of turf cut off the floor that make a block of earth
   Hollow_Most    : constant := 64;      --  block columns a hollow in the ground may take (four square metres:
                                         --  a hovel's pad and a path fill one, as of 2026-11-13; more is low ground)
   Hollow_Reach_B : constant := 10;      --  and how far round a metre of path one is looked for (block columns),
   Hollow_Rise_B  : constant := 4;       --  and the most a column of path is raised to fill one (a metre)
   Tamp_S         : constant := 4.0;     --  seconds to make a square metre of the camp's ground ready
   Patch_Reach_M  : constant := 1.6;     --  it is worked from this near its middle, if no nearer can be got to
                                         --  (a bank is dug from the foot of it)
   Seat_Logs      : constant := 4;
   Seat_R         : constant := 2.0;     --  seat logs this far from the fire
   Fire_Stack     : constant := 4;       --  logs stacked by the fire, at most
   Log_Hours      : constant := 8.0;     --  a log's burning
   Die_Down_Hours : constant := 3.0;     --  then it dies down this long, and can be restoked on its embers
   Stoke_Ahead_Hours : constant := 2.0;  --  the fire is seen to for the night from this long before bedtime
   Fire_Sink_Hours   : constant := 1.0;  --  its flames sink through its last hour of wood, to
   Ember_Heat        : constant := 0.45; --  this much of its full heat as the die-down begins
   Instant_Log_Hours : constant := 4.0;  --  with the camp's labour off: a log's burning as it was
   Sticks_Hours   : constant := 1.5;
   Cook_Hours     : constant := 1.0;
   Pot_Points     : constant := 900;
   Pot_Low        : constant := 450;
   Balanced_Bonus : constant := 1.25;
   --  Honey finishes a meatless pot. The rest of the meal still
   --  needs real ingredients. One jar adds up to twelve food points.
   Honey_Bonus : constant := 12;

   procedure Zone_Camp (Centre : Vec3; Ok : out Boolean);
   --  The camp round Centre (a point on the ground, metres): marked, to be
   --  built by the band.  Refused (Ok False) once there is one, or where
   --  its ground anywhere is more than a metre above or below the middle's,
   --  or anything but grass stands on it (a tree, a bush, a stone, the
   --  stake, water), or a stockpile cell is on it, or a path or a zone
   --  comes within Camp_Clear_M of the fire.
   function Camp_Refusal return String;   --  why the last Zone_Camp was refused ("" if it was not)
   function Has_Camp return Boolean;
   procedure Stoke (Hours : Float);
   --  The camp's fire given Hours more of burning, as if wood had just
   --  gone on it; nothing is taken from any store.  A camp not built yet
   --  is built on the spot for it (its ground made ready, its hearth
   --  standing), as Supply conjures goods.  For scripted starts (--stoke)
   --  and the checks: a fire to look at without waiting for the band.
   --  Nothing without a camp.
   procedure Build_Camp_Now;
   --  The camp built on the spot: its ground ready, its hearth standing,
   --  nothing taken from anywhere.  For scripted starts (--camp-built) and
   --  the checks, as Supply is.  Nothing without a camp, or with one built.
   function Camp return Vec3;             --  the fire, on the ground
   type Camp_View is record
      Built    : Boolean := False; --  its hearth stands (the ring, the crossbar, the pot)
      Ground_Left : Natural := 0;  --  square metres of its ground still to be made ready
      Stones   : Natural := 0;     --  delivered for the ring, of Hearth_Stones
      Frame    : Natural := 0;     --  pieces of wood delivered for the crossbar, of Hearth_Wood
      Looking  : Float   := 0.0;   --  how far the band is looking for those (Looking_M)
      To_Dig   : Natural := 0;     --  blocks of earth still to dig off its floor, to level it
      To_Fill  : Natural := 0;     --  blocks its hollows still take
      Floor_Z  : Float   := -1.0;  --  the height its floor is levelled to (-1: left as it lies)
      Seats    : Natural := 0;     --  seat logs laid
      Logs     : Natural := 0;     --  stacked by the fire
      Fuel_H   : Float   := 0.0;   --  hours the fire burns on what is on it
      Burning  : Boolean := False;
      Dying    : Boolean := False; --  burnt out and dying down: embers, to be restoked
      Ember_H  : Float   := 0.0;   --  hours of the die-down left
      Heat     : Float   := 0.0;   --  how well it burns, 0 (out) .. 1
      Stew     : Natural := 0;     --  points ready in the pot
      In_Pot   : Natural := 0;     --  points of what is in it, not yet cooked
      Stirring : Boolean := False;
      Burnt    : Natural := 0;     --  logs the fire has taken, all told
      Set_Aside : Natural := 0;    --  of the stew, points promised to people on their way for a bowl
   end record;
   function Camp_State return Camp_View;

   procedure Set_Labour (On : Boolean);
   --  On (the default): what the player marks takes the band's labour: the
   --  camp is built and its fire tended by hand, as above, and paths are
   --  laid by the band (see paths).  Off: the colony as it was before any
   --  of that, for the older checks and reference logs: the camp stands
   --  and a path is laid the moment it is marked, and the fire feeds itself
   --  from its stack, a log every Instant_Log_Hours, with no dying down.
   --  Saved with the colony.
   function Labour return Boolean;

   --  Extra tasks: what the band does that is nobody's job (the camp's
   --  building, the paths' laying).  (John, 2026-11-11: "we should limit
   --  the amount of workers that can perform extra tasks".)  At most
   --  Extra_Hands are at them at once: one in Extra_Share of the living, at
   --  least one, unless a number has been set.  Whoever has a job turns to
   --  an extra task only while fewer than that are at them; the rest go on
   --  with their work.  Someone with no job never waits for a place (it has
   --  nothing else to do), but counts as a hand, at a task yet or not: while
   --  the idle are enough, nobody leaves a job.  The camp's building is the cook's own work, not
   --  an extra task for it: the cook neither waits nor counts there (at a
   --  path it is a hand like any other).  A load already in hand for the
   --  camp is always carried there.
   Extra_Share : constant := 3;
   procedure Set_Extra_Hands (N : Natural);
   --  At most N at extra tasks at once (0: by the rule above; Max_Members:
   --  everyone, as it was before there was a limit).  Saved with the colony.
   function Extra_Hands return Natural;   --  the limit now
   procedure Set_Levelling (On : Boolean);
   --  On (the default): a camp marked from now on has its floor levelled by
   --  the band, as above.  Off: its ground is left as it lies, as before
   --  2026-11-11, for the older reference logs.  Saved with the colony.
   function Levelling return Boolean;
   function At_Extra return Natural;      --  how many hands are at extra tasks now (the cook at its camp not counted)

   --  How far the band goes for what its camp's building takes: as far as
   --  it has to (John, 2026-11-10: "Don't place a distance limit on initial
   --  gathering, if they have to walk 200m to get stone they walk 200m").
   --  Its work is looked for within Work_Radius_M of the stake, and so
   --  first are the camp's stone and deadwood.  When all the ground that
   --  near has been looked through and holds none that can be got at, the
   --  band looks further: Reach_Step_M more at a time, each ring looked
   --  through before the next, until there is some or Far_Reach_Max_M is
   --  reached (which is as far as the ground can be kept in: the engine's
   --  limit, not a rule).  Whoever is free goes for it, however far; the
   --  rest go on with their work meanwhile.  Once the camp stands and
   --  everyone is back within reach of the stake, the band looks no further
   --  than its work again.
   --
   --  The colony's ground (the stacks the game keeps loaded for it, and
   --  waits for) follows: Ground_Reach_M is how far from the stake it has
   --  to reach now.  Work_Radius_M as a rule, so that nothing changes while
   --  nobody looks further; wider while the band looks or is afield, and as
   --  far as any stretch of path still to lay.
   Reach_Step_M    : constant := 16.0;
   Far_Reach_Max_M : constant := 256.0;
   function Ground_Reach_M return Float;
   function Looking_M return Float;
   --  How far from the stake the band is looking for what the camp's
   --  building takes (0: no further than its work).
   procedure Set_Stone_From (Metres : Float);
   --  For measurements and the checks, as Supply is: the camp's builders
   --  leave alone any stone nearer the stake than this, as if the nearest
   --  lay that far off (0, the default: none is left).  It sends the band
   --  far afield on ground where stone is never far.  Saved with the colony.
   function Camp_Turn return Float;
   --  The way the camp lies (radians): its zone's, a path's that passes
   --  within reach of its square, else east and north.
   function Firewood_Place return Vec3;              --  where the fire's stack of logs stands
   function Seat_Place (K : Positive) return Vec3;   --  K in 1 .. 2 * Seat_Logs: where one sits
   function Seat_Log (K : Positive) return Vec3;     --  K in 1 .. Seat_Logs: the middle of the log
   function Seat_Turn (K : Positive) return Float;   --  the way it lies (radians)
   function Cooking_Of (I : Positive) return Float;
   --  0 .. 1, from its seed: what made a cook good before there were skills
   --  (and still does with skills off).  Its aptitude for cooking is this
   --  spread over Aptitude_Lo .. Aptitude_Hi, so the band's best cook is who
   --  it always was.
   function Cooked return Natural;                   --  points of stew made, all told
   function Put_In_Pot (K : Item_Kind) return Natural;   --  of K, all told
   function Eaten_Raw (K : Item_Kind) return Natural;    --  of K, all told

   ------------------------------------------------------- skills

   --  People are better at some work than other work, and get better at
   --  what they do.  Each member has a level, 0 (none) .. 1 (mastery), in
   --  each skill, and an aptitude for each, Aptitude_Lo .. Aptitude_Hi, that
   --  says how fast it learns it: its own for life, from its seed.  The
   --  first five are the skills of the work there is; the rest only grow
   --  alongside, for the trades to come.
   --  (Saved by position: new skills go on the end.)
   type Skill_Kind is (Gathering, Forestry, Hunting, Portering, Cooking,
                       Building, Carpentry, Stonework, Farming, Tanning, Taming);
   subtype Working_Skill is Skill_Kind range Gathering .. Cooking;
   function Name (S : Skill_Kind) return String;   --  "forestry"

   --  The work a member can be at.  Handling is what has no skill in it:
   --  carrying, lifting, putting down, taking from a cell.
   --  Site_Work is building: making ground ready, bringing what a building
   --  takes and setting it up (the camp's hearth is the first).
   --  House_Raising is a builder's: laying a house's floor, walls and roof.
   type Work_Kind is (Handling, Picking, Felling, Stalking_Game, Butchering, Reaping, Quarrying, Drawing_Water,
                      Camp_Keeping, Site_Work, House_Raising, Joinery);
   subtype Skilled_Work is Work_Kind range Picking .. Joinery;
   Own_Skill : constant array (Skilled_Work) of Skill_Kind :=
     [Picking => Gathering, Felling => Forestry, Stalking_Game => Hunting, Butchering => Hunting,
      Reaping => Portering, Quarrying => Portering, Drawing_Water => Portering, Camp_Keeping => Cooking,
      Site_Work => Building, House_Raising => Building, Joinery => Carpentry];

   --  How fast the band works and walks (John, 2026-11-12: "also can we
   --  increase the work and travel speed of serfs by about 50%"): every
   --  work rate, and every pace over the ground, is multiplied by the
   --  colony's pace.  Serf_Pace is what a colony is founded with; 1 is the
   --  band as it was until then, which a colony loaded from before it
   --  keeps, and which the older sections of the checks and the seven
   --  older reference runs are held at (Set_Pace, --pace 1).  Saved with
   --  the colony.  Nothing else goes by it: not hunger, the clock, a
   --  hunter's patience at its aim, how fast a skill is learnt (an hour at
   --  the work is an hour of practice still) or the deer.
   Serf_Pace : constant := 1.5;
   procedure Set_Pace (To : Float);
   function Pace return Float;

   --  A level's worth.  Every timer of skilled work runs at
   --     rate = pace x condition x skill x direction
   --  condition: Starving_Pace with an empty belly, else 1; skill: from
   --  Novice_Rate with none of the work's own skill to Master_Rate at
   --  mastery (1 at a third of the way: the pace before there were skills);
   --  direction: what whoever directs it adds, 1 for everyone until a trade
   --  directs helpers.  Handling goes by condition and direction alone, and
   --  walking by condition.  A hunter's chance to hit is today's times
   --  Novice_Aim .. Master_Aim (never over Best_Aim), and a cook's pot holds
   --  Novice_Pot .. Master_Pot of what went into it.
   Novice_Rate : constant := 0.75;
   Master_Rate : constant := 1.5;
   Novice_Aim  : constant := 0.8;
   Master_Aim  : constant := 1.4;
   Best_Aim    : constant := 0.95;
   Novice_Pot  : constant := 0.9;
   Master_Pot  : constant := 1.2;

   --  Skill by doing.  An hour on a job is an hour of practice: the whole
   --  trip (going out, the work, carrying it home), by the work done, not
   --  the job held (a cook out gathering learns gathering).  It teaches the
   --  work's own skill in full and the skills beside it by the fractions in
   --  Learns.  A level closes on mastery at a rate of its aptitude over
   --  Learn_Hours: fast from nothing, slower the better it is; Learn_Hours
   --  of work at aptitude 1 leave about a third of the gap.  Nothing is
   --  learnt idle, eating or asleep, and nothing is forgotten.
   Learn_Hours : constant := 600.0;
   Aptitude_Lo : constant := 0.5;
   Aptitude_Hi : constant := 1.5;
   type Shares is array (Skill_Kind) of Float;
   Learns : constant array (Work_Kind) of Shares :=
     [Handling      => [others => 0.0],
      Picking       => [Gathering => 1.0, Farming => 0.2, Cooking => 0.1, others => 0.0],
      Felling       => [Forestry => 1.0, Building => 0.15, Carpentry => 0.1, others => 0.0],
      Stalking_Game => [Hunting => 1.0, Taming => 0.1, others => 0.0],
      Butchering    => [Hunting => 1.0, Tanning => 0.3, Cooking => 0.2, others => 0.0],
      Reaping       => [Portering => 1.0, Farming => 0.3, others => 0.0],
      Quarrying     => [Portering => 1.0, Stonework => 0.3, others => 0.0],
      Drawing_Water => [Portering => 1.0, others => 0.0],
      Camp_Keeping  => [Cooking => 1.0, others => 0.0],
      Site_Work     => [Building => 1.0, Stonework => 0.2, others => 0.0],
      House_Raising => [Building => 1.0, Carpentry => 0.3, Forestry => 0.1, others => 0.0],
      Joinery       => [Carpentry => 1.0, Building => 0.2, others => 0.0]];

   --  What people arrive with: Start_Lo .. Start_Hi in each working skill
   --  (an elder Elder_Start more, a child Child_Start of it), up to
   --  Trade_Start in the others.  A band's mean is about a third: on the
   --  whole it works at the pace it did before there were skills.
   Start_Lo    : constant := 0.15;
   Start_Hi    : constant := 0.5;
   Elder_Start : constant := 0.2;
   Child_Start : constant := 0.5;
   Trade_Start : constant := 0.1;

   --  The short work times (seconds): what has no skill in it.
   Store_S        : constant := 1.0;    --  putting a load down in a stockpile cell
   Lift_Log_S     : constant := 1.2;    --  a log on to the shoulder
   Lift_Carcass_S : constant := 2.5;    --  a deer across the shoulders
   Take_S         : constant := 1.0;    --  taking what was set aside from a cell
   Put_In_S       : constant := 1.0;    --  into the pot, on to the fire or its stack, a seat log laid
   Stalk_Patience_S : constant := 90.0; --  a stalk with no shot in this long is given up for a while

   procedure Set_Skills (On : Boolean);
   --  On (the default): as above.  Off: everyone works at the one pace,
   --  aims and cooks as before there were skills, and learns nothing (the
   --  levels stay).  Saved with the colony.
   function Skills return Boolean;

   function Skill_Of (I : Positive; S : Skill_Kind) return Float;      --  0 .. 1
   function Aptitude_Of (I : Positive; S : Skill_Kind) return Float;   --  Aptitude_Lo .. Aptitude_Hi
   procedure Set_Skill (I : Positive; S : Skill_Kind; Level : Float);
   --  For scripted starts and the checks, as Supply is: nobody's to do.

   function Has_Skill (J : Job_Kind) return Boolean;                   --  every job but Unassigned
   function Job_Skill (J : Job_Kind) return Skill_Kind with Pre => Has_Skill (J);
   --  The skill of a job's own work.

   function Work_Of (I : Positive) return Work_Kind;
   --  What member I is at now, for its practice: Handling when it is at
   --  nothing that teaches (idle, eating, asleep).
   function Work_Rate_Of (I : Positive; W : Work_Kind) return Float;
   --  The rate member I would do work W at now: condition x skill x direction.
   function Direction_Of (I : Positive) return Float;
   --  What its director's direction adds to its work: 1 for everyone, until
   --  a trade directs helpers (then by that director's skill).
   function Hit_Chance_Of (I : Positive; Metres : Float) return Float;   --  hunter I's, at that range
   function Pot_Yield_Of (I : Positive) return Float;
   --  What cook I's pot holds of what went into it (before the bonus for
   --  meat and greens together).

   ------------------------------------------------------- zones

   --  A zone is a piece of ground the player has marked for a use: a thing
   --  of its own, with a kind, borders and what is inside them.  Stockpiles
   --  and the camp are the first two kinds.  One zoning is one zone: a
   --  stockpile zoned in one go owns the cells it got (its borders are the
   --  box round them), and two that touch stay two.  Zones are numbered
   --  from 1 in the order they were made, and keep their numbers.
   --
   --  Information belongs to what is in the world, and a zone is where it
   --  is gathered: what lies inside its borders, what is on its way in and
   --  out, who is there.  That is all anyone is shown of it (Zone_At), and
   --  what is not in a zone nobody keeps count of.
   --
   --  A zone's ground.  A zone is the ground it fills, kept block column by
   --  block column, so it has whatever outline its place gives it:
   --    fill       its ground is every free block column of its lot that
   --               can be reached from where it was begun without crossing
   --               a path, a zone, a ledge higher than Zone_Step_M or
   --               anything standing in the way.  It is shown filled in.
   --    snap       the lot is a rectangle turned to lie along the nearest
   --               path, whatever way that runs; a side that comes within
   --               Snap_M of a path's edge is drawn out to it, so no strip
   --               of no man's land is left between.
   --    terminate  the fill stops at the path: ground a path lies on is
   --               never a zone's, and a lot drawn across a path keeps to
   --               the side it was begun on.
   --  No block column is ever in two zones, or in a zone and a path.
   --  (Zone_Kind is saved by position: new kinds go on the end.)
   Snap_M      : constant := 1.0;    --  a lot's side this near a path's edge is drawn out to it
   Zone_Step_M : constant := 0.5;    --  a zone does not climb a ledge higher than this
   Max_Lot_M   : constant := 64.0;   --  a lot's sides, at most
   Camp_Clear_M : constant := 3.0;   --  the fire is refused nearer a path or a zone than this
   Camp_Step_M  : constant := 2.0;   --  the camp's own ground may step this much (it lies within a metre of its middle)
   Snap_Facing  : constant := 0.64;  --  a side is drawn out to a path it faces to within 50 degrees (the cosine)

   type Zone_Kind is (Stockpile_Zone, Camp_Zone, Habitation_Zone, Stable_Zone, Fisher_Zone);

   --  What is built on a zone takes materials, delivered to it by the band
   --  (see the camp): by kind of zone.  A stockpile takes nothing yet (its
   --  storehouse, its fences and its coverings will be rows here).  What a
   --  housing zone takes is not a number of its kind's: it is what its
   --  houses' blueprints count up to (see housing), and is asked for the
   --  same way.
   type Build_List is array (Zone_Kind) of Per_Kind;
   Build_Takes : constant Build_List :=
     [Stockpile_Zone  => [others => 0],
      Camp_Zone       => [Stone => Hearth_Stones, Wood => Hearth_Wood, others => 0],
      Habitation_Zone => [others => 0],
      Fisher_Zone     => [others => 0],
      Stable_Zone     => [others => 0]];       --  (its pen's fence: what its blocks take, counted from them)

   subtype Way_Index is Natural range 0 .. 7;
   --  One of the eight ways a path can run: east, north-east, north,
   --  north-west, west, south-west, south, south-east (see placements).

   type Zone_View is record
      Kind   : Zone_Kind := Stockpile_Zone;
      Lo, Hi : Vec3 := (0.0, 0.0, 0.0);      --  opposite corners of the box round its ground (Z: its lowest and highest)
      Turn   : Float := 0.0;                 --  the way its lot lies: its path's, within 45 degrees of east (radians)
      Along, Across : Float := 0.0;          --  how far its ground reaches along that way and across it (metres)
      Blocks : Natural := 0;                 --  its ground, in block columns (sixteen to a square metre)
      Built  : Boolean := True;              --  what is to be built on it stands (a stockpile needs nothing built)
      Got    : Per_Kind := [others => 0];    --  delivered for its building, of Build_Takes
      Yard   : Boolean := False;             --  a stockpile's zone that is the stockyard (the storehouse's)
      Leaving : Boolean := False;            --  a stockpile ordered removed: gone when the last thing is carried off it
      Purpose : Pile_Purpose := No_Purpose;  --  a stockpile's: what the player has designated it for
      Cells  : Natural := 0;                 --  a stockpile's places for things (the camp's: those open in the
                                             --  corners of its square, Set_Corner_Store; else it has none)
      In_Use : Natural := 0;                 --  of those, holding something or promised to it
      Stored : Per_Kind := [others => 0];    --  the camp: what lies on the places in its corners, open or closed
      Overflow, Over_In_Use : Natural := 0;  --  and its overflow's places, and of those in use
      Holds  : Per_Kind := [others => 0];    --  what lies in it (the camp: its firewood; the pot is in Camp_State)
      Coming : Per_Kind := [others => 0];    --  on its way there, room set aside for it
      Going  : Per_Kind := [others => 0];    --  set aside for someone on the way to take it
      People : Natural := 0;                 --  the living inside its borders
      Homes  : Natural := 0;                 --  housing: the houses begun on it, standing or not,
      Homes_Built : Natural := 0;            --  and those of them that stand
      Short  : Per_Kind := [others => 0];    --  housing: what its houses still take that has not been delivered
      No_Room : Boolean := False;            --  housing: someone is without a house, none is being built for them
                                             --  and no lot is laid out to begin one on (the player's to mend)
      Lots   : Natural := 0;                 --  housing: the lots laid out on it for houses not yet begun
      Placed : Boolean := False;             --  it was put down whole, with its path (see placements): its frame,
      From   : Vec3 := (0.0, 0.0, 0.0);      --  where its front begins on its path's middle line,
      Way    : Way_Index := 0;               --  the way its path runs from there (it lies on the left of that),
      Along_B : Natural := 0;                --  and how many blocks of path lie along its front
      Rim    : Natural := 0;                 --  a stockpile put down with a strip kept round it for its walls
                                             --  (Set_Pile_Rim): its box begins that much further from its path's
                                             --  edge; how many rings wide (Rim_M each: Set_Wall_Steps)
      Stepped : Boolean := False;            --  and its walls stand in it stepped, a ring a lift (Set_Wall_Steps)
   end record;
   function Zone_Count return Natural;
   function Zone_At (Z : Positive) return Zone_View;
   --  **Stone that stands sheer for more than a lift, at any zone** (a measure, for colony_run --sheer-stats:
   --  nothing of the colony reads it; the rule set of 2026-12-12, its first count, "stone standing sheer for
   --  more than a lift", read from the ground and never asking the zone's kind).  Pile_Rim_Count has it of a
   --  zone whose walls the strip's own routine builds (a stockpile, a stable); a house's site, the stockyard
   --  among them, carries its stone on its own rim, and nothing counted it.  Every block column that is the
   --  zone's ground, or nobody's ground no further than Sheer_Reach_B block columns from it (a strip), whose
   --  land's top is laid stone: how many, and how many of them stand more than Square_Lift_B over the land's
   --  top of a block column squarely beside them, by how many lifts that face asks (two, three, four or
   --  more), and the highest.
   Sheer_Reach_B : constant := 4;
   type Sheer_By_Lifts is array (2 .. 4) of Natural;
   --  (what lies straight out from a sheer block column of a house's site, on each side of it that is not
   --  that site's: where the further lifts of a stepped wall would have to stand, or what the site is held
   --  up over)
   type Sheer_Beyond is
     (Beyond_Nobody,          --  no zone's ground, no path's strip, no strip kept
      Beyond_Own_Zone,        --  the same zone's ground that is no house's site (a lot's land)
      Beyond_Other_Zone,      --  another zone's ground
      Beyond_Path,            --  a path's strip
      Beyond_Strip,           --  a strip kept for a wall (the square's, a zone's)
      Beyond_Earlier_Site,    --  the site of a house begun before this one
      Beyond_Later_Site);     --  the site of one begun after it
   type Sheer_Beyond_Count is array (Sheer_Beyond) of Natural;
   type Zone_Sheer_View is record
      Stone   : Natural := 0;          --  block columns topped with laid stone, on the zone or by it
      Sheer   : Natural := 0;          --  of them: more than a lift over one squarely beside them
      Lifts   : Sheer_By_Lifts := [others => 0];     --  of those, by the lifts the face asks (4: four or more)
      Most    : Natural := 0;          --  the highest such face, in blocks
      Most_X, Most_Y : Integer := 0;   --  (where)
      --  (of the sheer ones, those that are a block column of a house's site, by what the face stands over:
      --  that site's own ground, the land held back; ground that is not that site's, the site held up.  And
      --  what lies beyond them: of one that holds land back, each side of it that faces a block column not
      --  that site's, by what that column is (one that faces two is counted at both); of one that holds its
      --  site up, each such side the face stands more than a lift over)
      Site_Back, Site_Up : Natural := 0;
      Back_Beyond, Up_Beyond : Sheer_Beyond_Count := [others => 0];
      --  (and of the sheer ones of a house's site, those that are a block column of its way in, a step of its
      --  stair or its landing by the path, or one of the flight's own block level with a step beside it and
      --  sheer over the yard's plain floor alone: the flight's own flank over the floor beside it, no bank's
      --  wall)
      Stair : Natural := 0;
   end record;
   function Zone_Sheer_Count (Z : Positive) return Zone_Sheer_View;
   --  (a measure, for the checks and colony_run --sheer-stats)  The block columns house H's builder makes
   --  ready (its site's, an earlier neighbour's along it, the land's that its stepped wall takes) whose
   --  ground is not as its plan has it now: its top off the plan's, or a row of its wall not laid stone.
   --  Counted when asked; what grows on them is not looked at.  None, of a house whose ground was made by its
   --  plan and is planned again as it stands (a site keeps nothing: what is built must read as built).
   function Site_Off_Plan (H : Positive) return Natural;
   function Zone_Of_Cell (K : Positive) return Natural;   --  the zone that owns stockpile cell K
   function Zone_On (X, Y : Float) return Natural;
   --  The zone whose ground (X, Y) is (0: none).
   function Zone_Top (X, Y : Float) return Float;
   --  The top of the zoned ground at (X, Y), metres (below 0: not zoned).
   function Camp_Zone return Natural;                      --  the camp's zone (0: no camp)

   --  A zone's ground, for whatever draws it: strips of block columns
   --  X0 .. X1 in row Y (west to east, rows south to north) whose tops are
   --  the top of block Z.
   type Zone_Run is record
      Y, X0, X1 : Integer := 0;
      Z         : Integer := 0;
   end record;
   function Zone_Runs (Z : Positive) return Natural;
   function Zone_Run_At (Z, K : Positive) return Zone_Run;   --  K in 1 .. Zone_Runs (Z)
   function Zones_Version return Natural;   --  moves on whenever any zone's ground does

   --  What a zoning would give, with nothing changed: for showing a lot
   --  before it is taken.  The plan's ground is Planned_Run_At, until the
   --  next plan or zoning.
   type Lot_Corners is array (1 .. 4) of Vec3;
   type Lot_Plan is record
      Ok     : Boolean := False;      --  it would be taken
      Corner : Lot_Corners := [others => (0.0, 0.0, 0.0)];   --  the lot as drawn, turned to its path
      Turn   : Float := 0.0;
      Cells  : Natural := 0;          --  places for things it would get
      Overflow : Natural := 0;        --  and places for its overflow, round it (see stockpiles)
      Blocks : Natural := 0;          --  ground it would fill (block columns)
   end record;
   function Plan_Stockpile (X0, Y0, X1, Y1 : Float) return Lot_Plan;

   --  The stockpile the player places (John, 2026-11-17: "Change stockpile
   --  to a onetime placement of a 10x10 zone"): one click beside a path
   --  (within Square_Snap_M of its middle), and a stockpile Stockpile_Side_M
   --  square is zoned there: on the click's side of the nearest path, its
   --  front on the path's edge, the click across from its middle, on the
   --  whole metres of its lot (a hundred places where nothing stands in the
   --  way).  Laid out and refused as Zone_Stockpile's two corners are; and,
   --  with One_Stockpile, refused once any stockpile is zoned ("the
   --  stockpile is placed once").  Zone_Stockpile (two corners) is the
   --  scripts' and the checks', of any size, as before.  Set_One_Stockpile
   --  (False): the player's places a stockpile as often as asked (the
   --  square all the same).  Saved.
   Stockpile_Side_M : constant := 10.0;
   Square_Snap_M    : constant := 12.0;
   procedure Place_Stockpile (X, Y : Float; Cells : out Natural);
   function Plan_Stockpile_At (X, Y : Float) return Lot_Plan;
   function Plan_Stockyard (X0, Y0, X1, Y1 : Float) return Lot_Plan;   --  (what Zone_Stockyard would take)
   function Stockpile_Count return Natural;
   procedure Set_One_Stockpile (On : Boolean);
   function One_Stockpile return Boolean;
   function Plan_Camp (Centre : Vec3) return Lot_Plan;
   function Planned_Runs return Natural;
   function Planned_Run_At (K : Positive) return Zone_Run;

   ------------------------------------------------------- placements

   --  A zone put down whole, with its path (John, 2026-11-20: "let's lock
   --  the size of the stockpile, if the player places it, it will be a
   --  square box, lets fix the path artifcats by including the path in
   --  front of the stockpile, the player can rotate the placement.  Since
   --  the paths are now snapped to specific directions, they can either
   --  align it with an existing path, rotate and snap it to the end of or
   --  if they orientate it at an angle to the middle of a path it will snap
   --  at that angle to the path.  Along with a warning for overlap.  This
   --  should make things easy for us and the player; and allow us to make
   --  the angled zones their own grid").
   --
   --  A box is held by its middle and turned one of the eight ways a path
   --  can run.  Its path is a stretch along its front, begun on a corner
   --  of blocks and a whole number of blocks long; the box lies on the
   --  left of that way, from the path's edge back, Box_Side_M deep and as
   --  long as its front: Box_Side_M along a straight way; along a slanting
   --  one the least whole number of blocks that is not shorter (a slanting
   --  block is 35 cm long: 10.25 m for 10).  So no ground lies between a
   --  box and its path whichever way it is turned, and a box cannot wrap
   --  round a path's end or be broken by one (his "path artifacts are when
   --  the zone collides with the path and part spills/wraps over the end,
   --  or disrupts the box").
   --
   --  Near a path that lies one of the eight ways on the corners of blocks
   --  it is drawn to it, by the least move of:
   --    along      turned the way that path runs, or straight back along
   --               it, its front within half its depth and half a path of
   --               that path's line: its path is that line, and nothing new
   --               is laid where a path lies already; an end of its front
   --               within Box_Snap_M of an end of that path is put there
   --               (the path goes on from its end, or the box stands flush
   --               with it);
   --    an end     turned another way, an end of its front within
   --               Box_Snap_M of a path's end: its path begins or ends
   --               there, a corner;
   --    the middle turned another way, an end of its front within
   --               Box_Snap_M of a path's line: its path meets that line
   --               there, a branch at that angle.
   --  Where its path meets another so, the box begins as many blocks on as
   --  keep it off that path (two, squarely; one, aslant on the open side;
   --  on the side that path runs into it cannot be kept off it, and is
   --  refused).  Away from any path it lies where it is held, its front
   --  begun on the nearest corner of blocks.
   --
   --  It is refused, Box_Refusal saying why, where there is no ground under
   --  its path's ends, where its path could not be laid (a zone or the
   --  lord's cart in its way), where any of its box is a zone's ground or a
   --  path's already (his "warning for overlap ... the click is refused
   --  for special zones"), or where its ground gives it no place.  What is
   --  placed is its kind's zone: its ground the block columns that lie
   --  within it ("the .25m blocks around it that will fit the zone"), its
   --  places on its own whole metres from its front's beginning.  The zone
   --  keeps its frame (Zone_View's Placed, From, Way, Along_B): what is
   --  built on an angled zone is to be kept on that grid.
   --
   --  Box_At is the one routine that says where a box held at a point lies:
   --  whatever shows it and whatever places it ask it, and held by its own
   --  middle (Box_Middle) a box is given back as it is.
   --  Set_Box_Place (False), --no-box-place: the player's stockpile is zoned
   --  corner to corner, as before.  Saved.
   type Box_Kind is (Stockpile_Box, Stockyard_Box, Stable_Box);
   type Box_Snap is (Free, Along_Path, At_End, At_Middle);
   type Placement is record
      Add_To   : Natural := 0;             --  an existing stable whose rear is being extended
      Bays     : Natural := 0;             --  stable stalls to build, zero for the old fixed plan or another zone
      Ok       : Boolean := False;         --  there is ground under both ends of its path
      Kind     : Box_Kind := Stockpile_Box;
      From, To : Vec3 := (0.0, 0.0, 0.0);  --  its path's middle line (longer than its front where it meets a path)
      Front    : Vec3 := (0.0, 0.0, 0.0);  --  where its front begins on that line
      Way      : Way_Index := 0;
      Along_B  : Natural := 0;             --  blocks along its front
      Snap     : Box_Snap := Free;
      Corner   : Lot_Corners := [others => (0.0, 0.0, 0.0)];   --  its box: 1 and 2 along its front, from its beginning
      Rim      : Natural := 0;             --  a stockpile to be made one level: a strip is kept round it for its walls,
                                           --  its box that much further from its path's edge and its pathway that
                                           --  much further out (Set_Pile_Rim); how many rings wide (Set_Wall_Steps)
      Stepped  : Boolean := False;         --  and its walls will stand in it stepped (Set_Wall_Steps)
   end record;
   Box_Snap_M : constant := 2.0;
   --  **Paths lie side by side** (John, 2026-12-09: "Paths no longer overlap, so when you're building
   --  hovels and connecting them to the square, whatever, the paths connect together along their length.
   --  They don't overlap.  Same with the stable, same with the stockyard.  The pathways no longer overlap.
   --  They will connect together.  The habitation with the hovels and stuff, with habitation on both
   --  sides of the pathway, that will remain a single 1 meter wide pathway"; his page of that day:
   --  "HOVEL PATHWAY + SQUARE PATHWAY = 2m").  A zone put down along a path took that path for its own
   --  (its front on that path's line: "nothing new is laid where a path lies already").  Now, where that
   --  path is another's, the zone brings its own and lays it beside: its front's line a path's width
   --  further out on its own side (Path_Width_M squarely; aslant Beside_Slant_B blocks along X and along
   --  Y, 1.06 m: across a slanting line the corners of blocks come every 35 cm), so that the two strips
   --  lie side by side and there are two metres of path between the two zones.  A path is another's
   --  where it is the square's own, or where some zone's ground lies along it on the other side (within
   --  a block of its strip's edge, over the length the new zone would lie along it).  Housing shares a
   --  path with housing, as it did; a path nobody's ground lies along on the other side (one the path
   --  tool laid, a road, the far end of a long path) is taken as it was.
   --  Of a box (Box_At) and of housing pulled along a path (Pull_Line: it is then a line of its own,
   --  beside that path, as long as it was pulled; begun on that path's own line, on the side whose
   --  ground is nobody's).  Aslant, a row of blocks lies between two such strips (18 cm): it is the
   --  path's to lay, as the ground between a path and a zone beside it is (Set_Path_Verge, whose rule
   --  takes a column with a strip of its own stretch squarely on one side of it and the strip of a
   --  stretch that runs the same way on another).
   --  Set_Paths_Beside (False), --no-paths-beside: a zone takes the path it is put down along, whosever
   --  it is, as before.  Saved with the colony since blob 70 (a horse is backed in by it long after the
   --  zones are put down: Go_Stable_Cart); Reset leaves it as the program has it.
   Beside_Slant_B : constant := 3;
   procedure Set_Paths_Beside (On : Boolean);
   function Paths_Beside return Boolean;
   function Box_Side_M (Kind : Box_Kind) return Float;
   function Box_At (Kind : Box_Kind; Middle : Vec3; Way : Way_Index) return Placement;
   function Box_Middle (P : Placement) return Vec3;
   --  **A box is drawn to the nearest front it can be put down at** (2026-12-13; found the night of
   --  2026-12-12 at two of the fourteen awkward squares; John, 2026-12-12: "things need to be intuitive").
   --  Box_At offers every front within reach of where the box is held and took the nearest, whether or not
   --  the box could lie there: with a neighbour's pathway ending by the square's corner the nearest was the
   --  line of that pathway's side stretch carried on, through the square ("a zone is in the way of its path")
   --  or with its box over a path ("it overlaps a path"), where the square's own path, a few decimetres
   --  further from the hand, would do.  With the rule, a front at which the box would lie over a zone's
   --  ground or a path, or its own path would run through a zone, gives way to the nearest of the others at
   --  which it can be put down; if it can be put down at none of them the nearest stands and is refused as
   --  it was.  Only those three refusals, which are of what the front was drawn to: a box refused for its
   --  ground (too steep, a fall of more than three metres, no ground), for a cart or for a count is refused
   --  where it is held, and the player is told why.
   --  Set_Front_Search (False), --no-front-search: the nearest, as before.  Not saved (it is asked as a box
   --  is put down, and what is put down is saved).
   procedure Set_Front_Search (On : Boolean);
   function Front_Search return Boolean;
   --  **A stockpile's pathway goes round its perimeter** (John, 2026-12-10: "The only zones right now
   --  that get paths around their perimeter are the stockpiles and the square"; his pages of
   --  2026-12-09: "PATHWAY PEREMETER" with an arrow to the lumber stockpile's edge, "PATH +1m" along
   --  it, "HOVEL + STOCKPILE PATH +2m" between it and the habitation beside it; his document since
   --  0.18: "put down whole with a pathway round its perimeter").  A stockpile put down whole had the
   --  path along its front.  Now three more stretches are ordered with it, along its two sides and
   --  its back, a path's width each, outside its ten metres (twelve by twelve with them, as the
   --  square is seventeen with its own), and the band lays them as it lays any path.  Squarely their
   --  lines lie half a path outside its box.  At 45 degrees they lie on the nearest lines of block
   --  corners that keep off it: three rows of corners out from its sides (53 cm), and its back's
   --  line the first such row a path's width or more behind its box that meets them on a corner
   --  (11.14 m from its front's line: the row of blocks between is the path's to lay, Set_Path_Verge).
   --  **Nothing is refused for them** (his "we don't want to limit the player", 2026-11-19): a part
   --  of one that would lie on a zone's ground, over a cart, or along another path's strip beside
   --  its own line (pathways do not overlap: that path is its pathway there) is left out, and the
   --  rest is ordered; where a path lies along a stretch's very line already, nothing new is laid.
   --  A zone put down along one of them later lays its own path beside it, as along any zone's path
   --  (Set_Paths_Beside): two metres between the two zones.  They are paths like any other from then
   --  on: an order to take one away is refused while the stockpile stands and takes it once the
   --  stockpile is gone, and they stay when the stockpile is removed.  A box held over or beside one
   --  is put down along it as along any path; two stockpiles side to side share the stretch between
   --  them (its line is taken: nothing new is laid there).
   --  Not the stockyard's and not the stable's: "the only zones right now".  (Mine: that it lies
   --  outside the stockpile's 10 x 10 m; and its corners' outermost block columns, which no
   --  stretch's strip reaches, as at any corner two paths make.)
   --  Set_Pile_Ring (False), --no-pile-ring: a stockpile has the path along its front alone, as
   --  before.  Not saved: a stockpile is put down by the rule as the program has it.
   --  Box_Ring_Left: parts of such pathways left out since the program began (for the tools).
   procedure Set_Pile_Ring (On : Boolean);
   function Pile_Ring return Boolean;
   function Box_Ring_Left return Natural;
   Max_Ring_Runs : constant := 12;
   type Ring_Run is record
      A, B : Vec3 := (0.0, 0.0, 0.0);
   end record;
   type Ring_Runs is array (1 .. Max_Ring_Runs) of Ring_Run;
   type Box_Plan is record
      Where : Placement;
      Lot   : Lot_Plan;                    --  Lot.Ok: it would be taken (its ground: Planned_Run_At)
      New_Path_M : Float := 0.0;           --  metres of its path that no path lies along yet
      Ring   : Ring_Runs;                  --  a stockpile's pathway round its other three sides: what would be
      Ring_N : Natural := 0;               --  ordered of it (Set_Pile_Ring), how many metres that is,
      Ring_M : Float := 0.0;               --  and how many parts of it are left out
      Ring_Left : Natural := 0;
   end record;
   function Plan_Box (Kind : Box_Kind; Middle : Vec3; Way : Way_Index) return Box_Plan;
   procedure Place_Box (Kind : Box_Kind; Middle : Vec3; Way : Way_Index; Cells : out Natural);
   --  (for the tools: how many parts of placed boxes' own paths, where no path lay along their line,
   --  had nothing a path could be laid on and were left out, since the program began)
   function Box_Paths_Unlaid return Natural;
   function Box_Refusal return String;     --  why the last Plan_Box or Place_Box was refused ("" if it was not)
   --  What lies in a zone that was put down whole, for measuring it
   --  (colony_run --box-stats): the block columns whose middles lie in its
   --  box; of those its own ground, a path's, another zone's, and nobody's
   --  (ground it could not take: something stands there, or a ledge); and
   --  of nobody's, those within a metre of its front, between it and its
   --  path, where there should be none on open ground.  All nought for a
   --  zone that was not put down so.
   type Box_Count is record
      Box, Its_Own, Path, Other, Bare, Front_Bare : Natural := 0;
   end record;
   function Box_Counts (Z : Positive) return Box_Count;
   procedure Set_Box_Place (On : Boolean);
   function Box_Place return Boolean;
   --  A tree that stands in a stockpile put down whole is felled and taken
   --  out (John, 2026-11-20: "fell the tree in the stockpile"): its foot is
   --  the stockpile's ground, a place lies over it (closed, nothing put
   --  there, while the tree stands), whoever has a place at an extra task
   --  fells it, its stump and roots are earth from then on, and its place
   --  is opened.  **The stump of a tree felled before the stockpile was put
   --  down** (a forester's work: the trees nearest a fire are the first to
   --  go) is taken out the same way, in the time the tree took to fell,
   --  and no log comes of it.  One to take out is a reason of its own for
   --  anyone to turn to the band's building (Think): there need be no camp
   --  to build, no path to lay and no cart to pull.  A bush or a boulder in
   --  it leaves places out, as ever.  Set_Box_Fell (False), --no-box-fell:
   --  a tree leaves places out too, as before.  Not saved; a stockpile put
   --  down with it off keeps its trees.
   procedure Set_Box_Fell (On : Boolean);
   function Box_Fell return Boolean;
   --  **A felled tree's logs fall where its feller can get to them** (2026-12-14; a fault found timing that
   --  day's work, colony_run --nav-stats).  They are put a metre beyond the trunk, away from the feller, at the
   --  highest floor a serf could stand on there; and that floor can be the top of something built, a metre up
   --  with no way onto it: the top rail of the stable's pen in the game as it is played.  The forester whose
   --  logs they are then goes for them again and again (some 314 times in 41 days), each time by a search of
   --  the whole map that ends short of them, a tenth of a second, and never lifts one.  With the rule, where no
   --  way is found from the feller to that place the logs lie at the feller's own feet.
   --  Set_Logs_Reach (False), --no-logs-reach: at the highest floor a metre beyond the trunk whatever it is,
   --  as before.  Not saved.
   procedure Set_Logs_Reach (On : Boolean);
   function Logs_Reach return Boolean;
   function Box_Trees_Left return Natural;    --  trees and stumps still to take out of such stockpiles

   ------------------------------------------------------- the homestake and the campfire one

   --  (John, 2026-11-20: "Let's merge the homestake and the campfire, no
   --  physical stake now, lets expand the campfire/homestake, to a 10x10
   --  area, terriform so the entire area is flat, and build a path around
   --  the perimeter.  The idea is when the campfire becomes obsolete, it
   --  can become the village center, or town square.  The player can start
   --  building off of it as the please"; and of the path: "place the path
   --  around the outside of the 10x10m so it will be 12x12m when it's
   --  built".)
   --
   --  One placement founds the colony: a square held by its middle and
   --  turned, squarely or aslant (Way: even or odd).  No post is raised; the
   --  stake's place is the fire's, the square's middle, on a corner of
   --  blocks, and everything that is measured from the stake is measured
   --  from there as before.  The band arrives round it.  The square is the
   --  camp's zone, Square_Side_M a side (aslant, 14.91 m: its path lies on
   --  the corners of blocks; ten metres and 9.96 until 2026-11-21, see
   --  Set_Square_Wide; eleven and 11.02 until 2026-12-09, see
   --  Set_Square_Fifteen), all of it the camp's floor: the band brings
   --  the whole of it to one level and treads it to bare earth, as it
   --  does the ground round a camp's fire, before the hearth is built.
   --  Round the outside of it lies a path, four stretches from corner to
   --  corner, laid by the band as any path is and brought to the square's
   --  level where the ground lies within half a metre of that; beyond that
   --  it lies as the ground does.  They are paths like any other: a box is
   --  drawn to them, a path goes on from their corners.
   --
   --  Refused (Square_Refusal says why) once there is a stake; where there
   --  is no ground under its middle, or water on it or on its path; where
   --  its ground (read under whatever stands on it) rises and falls more
   --  than Square_Fall_M from its middle's; where a boulder stands within
   --  Square_Core_M of its middle (the fire, its seats, its stack of wood);
   --  and where its floor, made level, would lie cut off: a floor a serf
   --  can step down off and not up onto again, or the other way about, on
   --  every side (a knoll, a hollow: less than two metres of its edge with
   --  ground beside it within a step of its level).
   --
   --  What stands on it.  **A tree is felled and taken out** (John,
   --  2026-11-20: "a tree left on a square, can stay in habitation zone, if
   --  it doesn't interfere with anything, or felled and removed anywhere
   --  else"): its foot is the square's ground like the rest; the band fells
   --  every tree that stands on the floor or on the path round it before
   --  the ground is made under it (anyone at the camp's building does, as
   --  a builder fells a stockyard's own), what is left of it, stump and
   --  roots, is earth from then on, its logs lie where it fell, and the
   --  camp is not built while one stands.  A boulder further out than
   --  Square_Core_M is left standing, and the floor is made round it.  A
   --  bush on its floor, and what hangs within a serf's height over it of
   --  a tree, is cleared when it is founded, and its ground is floor like
   --  the rest (left where the floor is filled up round it, a bush stands
   --  in a hole a serf drops into and cannot climb out of).
   --
   --  Set_Square_Fell (False), --no-square-fell: a tree is left standing, as
   --  it first was: one within Square_Core_M refuses the square; further
   --  out its foot is not the square's ground, the floor is made round it,
   --  and no forester fells it (felled, it would leave such a hole).  A
   --  square founded so keeps its trees whatever is set later.  Not saved.
   --  (colony_run --square-census counts the places that take a square;
   --  --square-scan founds and makes one at every place of a grid and looks
   --  each over for pits.)
   --
   --  Plan_Square is what Place_Square would take, nothing changed (its
   --  floor's ground: Planned_Run_At).  The zone keeps its frame: From the
   --  first corner of its path's line, Way, Along_B the blocks of one side.
   Square_Side_M : constant := 15.0;      --  (10.0 until 2026-11-21, and with Set_Square_Wide off; 11.0 until
                                          --  2026-12-09, and with Set_Square_Fifteen off: Square_Side_New)
   Square_Fall_M : constant := 1.5;
   Square_Core_M : constant := 4.0;
   --  (the rings reserved outside each side of its floor for a wall, below: side 1 along its way
   --  from its middle, 2 against it, 3 across it to the left, 4 to the right; squarely east, west,
   --  north, south; aslant north-east, south-west, north-west, south-east)
   type Square_Strips is array (1 .. 4) of Natural;
   type Square_Plan is record
      Ok     : Boolean := False;
      Way    : Way_Index := 0;
      Middle : Vec3 := (0.0, 0.0, 0.0);                        --  the fire's place
      Corner : Lot_Corners := [others => (0.0, 0.0, 0.0)];     --  its floor
      Ring   : Lot_Corners := [others => (0.0, 0.0, 0.0)];     --  the corners of its path's middle line
      Strip  : Square_Strips := [others => 0];                 --  what is kept outside each side for a wall
      Level_Row : Integer := -1;                               --  the row its floor's top is to be brought to (-1: left as it lies):
                                                               --  the very level Place_Square then founds it at
   end record;
   function Plan_Square (Middle : Vec3; Way : Way_Index) return Square_Plan;
   procedure Place_Square (Middle : Vec3; Way : Way_Index; Band_Size : Positive; Seed : Castle.Hash.U64;
                           With_Households : Boolean := False);
   function Square_Refusal return String;   --  why the last Plan_Square or Place_Square was refused ("" if it was not)
   function Square_Off_M return Float;
   --  How far the ground of the last square planned lies off its middle's,
   --  at the most (metres; where that was looked at: for measuring).
   function Camp_Is_Square return Boolean;   --  this colony was founded so
   procedure Set_Square_Fell (On : Boolean);
   function Square_Fell return Boolean;
   --  **A square is founded on the ground its plan read** (2026-11-21, found measuring the stockyard
   --  against 323 squares of seed 1): the plan's middle has the height of the highest floor there
   --  (Castle.Nav.Surface_Z: under a tree's crown, a bough or the tree's top), and the plan reads
   --  the fire's own ground under it.  The stake used to be asked for near the plan's middle's
   --  height: where a bough lay over the fire's own block column the stake's place, and the fire's,
   --  was put on the bough, four or five metres up, the band arrived on the tree tops round it
   --  ("the floor nearest the square's height") and whoever could not get down starved (11 places
   --  of 323; at two of four tried somebody starved); where the bough lay beside that column the
   --  founding found no ground within 4 m and refused what the plan had shown as taken (3 more).
   --  Now the stake is put on the ground the plan read (beside a tree's foot that stands on the
   --  fire's own place, the ground by it).  Set_Fire_Ground (False), --no-fire-ground: as it was.
   --  Not saved; nothing to a colony that is founded.
   procedure Set_Fire_Ground (On : Boolean);
   function Fire_Ground return Boolean;
   --  The square's size (John, 2026-11-21: "Let's expand the campfire/homestake square to 13x13m (with
   --  the footpath) so the campfire is in the center"): a floor of eleven metres, thirteen with its
   --  path; its ground is worked a square metre at a time, counted from its edges, so that the fire
   --  stands in the middle of the middle one (on ten metres it stood where four of them meet).
   --  Set_Square_Wide (False), --square-10: a square is founded ten metres, as it first was.  Not
   --  saved, and nothing to a square that is founded: that keeps the size it was founded with.
   procedure Set_Square_Wide (On : Boolean);
   function Square_Wide return Boolean;
   --  **The square of fifteen metres** (John, 2026-12-09, the overhaul's first step: "The square is going
   --  to be extended by 2 meters on on each on each side, and the corners of the square are going to be
   --  used as the intermediate storage at the beginning of the game"): a floor of fifteen metres,
   --  seventeen with its path (aslant 14.91 m, its path on the corners of blocks, as ever); its ground
   --  worked a square metre at a time from its edges, the fire in the middle of the middle one, as the
   --  square of eleven's is, and reaching Patch_Span each way.  Everything else of a square is as it
   --  was: its walls outside its floor, its stairs, its path stepped, and the ground it takes: no more
   --  than Square_Fall_M off its middle's.  Over its longer side fewer places are so level: round the
   --  place the game was played at until 2026-12-09 (1238 1058), of 709 middles tried, the square of
   --  eleven is taken at 132 squarely and 137 aslant, this one at 101 and 92 (colony_run
   --  --square-census 120 8), and that place itself, two metres off, takes none.  (With two metres
   --  allowed, the same slope over the longer side, 115 and 105 are taken, that place among them.  Left
   --  at a metre and a half, his to say: tried at two metres in a scratch copy at twelve places on
   --  2026-12-09, ten were made whole, banks of up to nine blocks walled; docs/systems/colony.md.)
   --  Set_Square_Fifteen (False), --square-11: a square is founded eleven metres, as before.  Not
   --  saved, and nothing to a square that is founded: that keeps the size it was founded with.
   --  Square_Side_New: the floor's side a square founded now would have (10, 11 or 15 m).
   procedure Set_Square_Fifteen (On : Boolean);
   function Square_Fifteen return Boolean;
   function Square_Side_New return Float;
   function Square_Side return Float;
   --  (the floor's side of the square this colony was founded on, metres: 10, 11 or 15; nought with none.
   --  A measure that looks a square over asks this for how far to look: colony_run's Pit_Reach.)
   function Stone_Stand (Bx, By, Bz : Integer; Where : out Castle.Math.Vec3) return Boolean;
   --  (where whoever prises stone off the boulder's block there is sent to stand, Stand_Beside's own
   --  answer; False where that block is no source of stone, no place is found, or, with
   --  Set_Stand_Home, the place cannot be got home from.  For a measure that asks whether such a
   --  place can be got back from: colony_run's look for pits.)
   --  **A place to stand at for stone is one that can be got home from** (found 2026-12-10 by the
   --  runner's look for pits, the first time it reached past a square's path: by a square at 944 900
   --  the river's bed, a metre beyond the path's corner, has a cell of water half a metre deep under
   --  a boulder's drop of a metre, with deeper water than is waded on its other sides.  The walking
   --  map lets one drop a metre and climb half: the cell is got into and not out of.  Stand_Beside
   --  takes the floor nearest a block that is walked or waded and is not rock, and named that cell
   --  as the place to stand for a block of the boulder over it; whoever prises stone walks into the
   --  cell of the place.  No run caught anybody there; whoever is sent starves.)  Now whoever sets
   --  out to prise stone off a block, for the stores, for a wall or off a path's strip, is sent only
   --  to a place with a way from it to the homestake: with none, that block is left as one with no
   --  way to it is, and the next is tried.
   --  Set_Stand_Home (False), --no-stand-home: as it was.  Not saved.
   procedure Set_Stand_Home (On : Boolean);
   function Stand_Home_Rule return Boolean;
   --  **A hollow of a square's floor shut in by standing rock is left out of its ground** (found
   --  2026-12-10, a square of fifteen metres at 800 980 made alone: the first of 273 with a pit of
   --  its own making, and the band's making of it has the same).  A boulder further out than
   --  Square_Core_M is left standing and the floor is made round it; the floor of fifteen metres
   --  reaches boulders the floor of eleven did not.  Where earth lies in a hollow of the rock, a cell
   --  of the walking map or more, and is dug down to the floor's level with the rest, the rock round
   --  it stands more than a step over it on every side: it is dropped into from the boulder's top
   --  and not climbed out of (there: three quarters of a metre square, a block dug off it).  Now such
   --  ground is no part of the square, as a tree's foot was not before trees were felled for one:
   --  at the founding, the walking map as the made square will have it is gone over from the middle,
   --  and a cell of the floor's earth that is walked and not come to both ways is left out of the
   --  square's zone.  It lies as it lay: nothing is dug or filled there.  A square keeps the ground
   --  it was founded with: nothing of this is asked again.
   --  Set_Rock_Hollow (False), --no-rock-hollow: as it was.  Not saved (the zone's ground is).
   --  Square_Hollow_Columns: block columns the last square planned or founded left out so.
   procedure Set_Rock_Hollow (On : Boolean);
   function Rock_Hollow return Boolean;
   function Square_Hollow_Columns return Natural;
   --  **Left as the land lies, a slice of the square's path has none of its hollows filled** (found
   --  2026-12-10: the one square of 273 of fifteen metres, made alone, that stood otherwise with its
   --  path laid last metre first: 780 860 at 45 degrees, one block column a block higher).  A slice
   --  of the square's path is brought to the floor's level whole, or left as the land lies; left, each
   --  column of it was still raised where it lay in a hollow, to the lowest of the ground beside it
   --  as that stood when its metre was laid.  There a dent of two columns lies beside coal in the
   --  turf, which a path's reading does not know: open, it was left; with the path beside it laid
   --  and raised first, what was left of it was closed and was filled.  Now a column of such a slice
   --  is laid at its own top and nothing else: what it becomes goes by nothing beside it.  (A first
   --  mend, any ground closing a hollow in, made two other squares of 155 stand otherwise and was
   --  taken out again the same morning.)
   --  Set_Slice_Left (False), --no-slice-left: as it was.  Not saved.
   procedure Set_Slice_Left (On : Boolean);
   function Slice_Left return Boolean;
   --  **The square's corners are its first store** (John, 2026-12-09: "the corners of the square are going to
   --  be used as the intermediate storage at the beginning of the game for storing, straw and initial pile of
   --  wood and food, stuff like that, at the square until the stockyard is built ... once the stockyard's
   --  built, everything's moved to the stockyard, the storehouse, and everything like it is now").  A square
   --  of fifteen metres is founded with places in its four corners: in each a triangle of places of a metre,
   --  Corner_Store_M of them along each side and one fewer in each row further in (his page of that day
   --  hatches the four corners so: "CORNERS INITIAL STORAGE"; fifteen a corner, sixty in all, fewer where
   --  the middle of one is not the square's own ground, a boulder's column: that one is not made; the nearest
   --  7 m from the fire, clear of where the band sleeps, Bed_Far_M, and five metres of each side left open
   --  between two corners): places as a stockpile's are, on the camp's own floor, the camp's zone their
   --  zone.  A carrier takes one that holds its kind and has room before an empty one (Corner_Gather_M:
   --  they are few, and a kind laid down a load to a place had every one in three days).  The band puts things
   --  there and takes them from there from its first hour, as at a stockpile, so a colony needs no stockpile
   --  put down to begin.  A place something stands in (a tree's foot, rock) takes nothing while it does.  The
   --  floor is made under them as under anything that lies on it, and what lies on one lies on the floor as
   --  it is then (Settle_Piles).
   --  Once the storehouse stands they are closed, and what lies on them is taken to the stockyard as a
   --  stockpile's ordered removed is: by a stockhand by hand, to the staging; by a porter with empty hands;
   --  never by cart.  Emptied, they are places no more (Corner_Places is nought then, and the corners are
   --  the square's floor).  A square of eleven metres has none: its corners lie where the band sleeps.
   --  Set_Corner_Store (False), --no-corner-store: a square is founded with no places, as before.  Not
   --  saved, and nothing to a square that is founded.  First values of mine.
   Corner_Store_M : constant := 5;
   Corner_Gather_M : constant := 30.0;   --  (an empty place of them is as good as one holding the kind this much
                                         --  further off: a kind is gathered on the places that hold it, Go_Store)
   procedure Set_Corner_Store (On : Boolean);
   function Corner_Store return Boolean;
   function Corner_Places return Natural;         --  the places the square's corners have now (none, or gone: 0)
   function Corners_Emptied_H return Long_Float;  --  (a measure: when the last of them was gone, game hours; not yet: < 0)
   function Corner_Moves return Natural;          --  (a measure: loads set out for off them once they were closed)
   --  **A special zone's area is kept whole** (John, 2026-11-21: "A rule, the area of a special zone
   --  like these takes precedent, so if a retaining wall is needed put it on the zones edge, shift the
   --  path. So the area of the campfire stays 11x11m + the wall on the sides if needed then the path
   --  that follows, the size can change overall").  A square founded under the rule has a strip kept
   --  outside each side of its floor where that side's bank will want a wall: Strip rings wide, a ring
   --  a block column squarely (25 cm) and a diagonal row of blocks aslant (18 cm): squarely one for
   --  each lift of the highest wall that side is to have, Strip_Most at the most; aslant two wherever
   --  a wall is wanted (35 cm: a path at 45 degrees that a stockpile or a turned house can lie along
   --  runs on every other diagonal of the block grid, and two sides' lines an odd number of rings
   --  apart cross at the middle of a block's edge).  Its wall stands in the strip
   --  and its path lies beyond: on that side the path's line is that much further out, the four
   --  stretches run between the corners where the four lines meet, and the square with its path is
   --  wider than thirteen metres by as much.  The floor is all floor: nothing of it is wall or ledge
   --  (a stair's steps are still cut into it from its edge, as they were; the strip before them is
   --  a landing of stone at the path's level).  **Where a side's path lies level with the floor the
   --  strip between them is laid level with both, as path**: a quarter metre of the path's length is
   --  brought to the floor's level strip and all, or not at all, so the path is that much wider
   --  there, and the strip is a wall's only where there is a bank.
   --
   --  The strips are judged when the square is planned, before any of it is made: from the ground as
   --  it lies and the level the floor is to have (Square_Plan.Level_Row: the level it is founded at,
   --  the ground under the feet of the trees that stand on it counted as the founding counts it;
   --  judged against a level reckoned without them, three squares of 320 on seed 1 were founded a
   --  block lower than their strips had been judged for, 2026-11-21), each side's path is tried at
   --  its place and further
   --  out, a ring at a time, until no quarter metre of its length would leave a bank of more lifts
   --  than the rings kept (a quarter metre all within Path_Level_B of the level is brought to it, and
   --  leaves none; else the bank is what the path's innermost column lies over or under the floor).
   --  They are the square's from then on, saved with it, and what Plan_Square shows.  What is built
   --  is still read from the path as laid (the walls, below), so where the two differ: beside a bank,
   --  what of a strip its wall does not want (and all of it where the path lies within a block of
   --  the floor) is brought to the path's level and capped with stone, the wall's top that much
   --  broader; a wall that wants more lifts than its strip has rings stands steeper, its outermost
   --  ring taking what is left; and on a side with no strip a bank is left earth, as banks were
   --  before there were walls.  None of the three takes any of the floor.  Square_Walls_State counts
   --  them.
   --
   --  Set_Square_Outside (False), --square-walls-inside: a square is founded with its walls on its own
   --  outermost quarter metre and its path a fixed ring, as squares were until 2026-11-21.  A square
   --  keeps the rule it was founded under (saved); one founded with its walls off (Set_Square_Walls)
   --  has no strips and is not under it.
   Strip_Most : constant := 3;
   procedure Set_Square_Outside (On : Boolean);
   function Square_Outside_Rule return Boolean;          --  (the switch)
   function Square_Is_Outside return Boolean;            --  this colony's square was founded under the rule
   function Square_Strips_Now return Square_Strips;      --  and its strips (none: no square, or not under it)
   function Square_Path_Middle (Side : Positive) return Vec3;
   --  The middle of the path along side Side (1 .. 4) of the square the colony was founded on, on the
   --  ground: for looking at it (colony_run --square-scan walks from there to the fire and back).
   function Square_Trees_Left return Natural;   --  trees still to fell on it
   --  (for the tools) **How the path round the square steps**, as it stands: each of its four
   --  sides' paths gone along a quarter metre at a time, from the line of the path it meets at its
   --  low end to that of the one at its high end (a slice: the block columns of the square's path
   --  across its width there), Visit told of each slice that has any: the side it runs along
   --  (1 .. 4), which quarter metre from the end its own stretch begins at (cut as that stretch is
   --  laid), how many there are in the side, its columns,
   --  and the lowest, the middle and the highest of their tops, in blocks over the floor's level
   --  (under 0: under it), and how many of them have a top of stone (a step's treads).  Read from
   --  the ground, whatever stretch laid it (a stockpile's or a stockyard's own path lies along a
   --  side's too).  Nothing before the floor's level is chosen.
   --  (colony_run --square-path, and its scan.)
   procedure For_Square_Path_Slices
     (Visit : not null access procedure (Side : Positive; Slice, Slices : Natural; Columns : Positive;
                                         Lowest, Middle, Highest : Integer; Stone : Natural));

   --  The square's walls and stair (John, 2026-11-20, of the banks of earth
   --  a square on rising ground has, its path level with it only where the
   --  land is within half a metre: "stone wall and stair, also step the
   --  stone walls towards the higher ground if over 1m. so from lower ground
   --  for each 1m of retaining wall step inwards .25").
   --
   --  Once the hearth stands, wherever the path round the square is laid
   --  and lies more than a block over or under its floor, the floor's edge
   --  is a wall of stone: against higher ground its top flush with the path,
   --  over lower ground holding the floor up.  The stone stands on the
   --  square's own outermost quarter metre (the path keeps its metre), as a
   --  hovel's walls stand on its own site.  **A wall over a metre is set
   --  back**: counted up from the lower ground, each further Square_Lift_B
   --  blocks of it stand a block column nearer the higher ground (against
   --  higher ground the lower lifts stand further into the floor, which is
   --  that much narrower on that side; over lower ground the outermost
   --  column is a ledge a metre over the path and the floor's edge a block
   --  in).  Aslant, a block column in is one diagonal row of blocks, 18 cm.
   --  Each lift is stone from its own lowest row to its top.
   --  **A stair** is cut into the floor for each side whose bank at its
   --  middle, over all a stair's width and all one way, is
   --  Square_Stair_Least_B to Square_Stair_Most_B blocks: a block a step
   --  from the path's level to the floor's, its treads of stone and the
   --  earth beside it faced with stone (squarely Square_Stair_B block columns
   --  wide, on two whole cells of the walking map, a step a block deep;
   --  aslant Square_Stair_Rows diagonal rows either side of its middle one,
   --  a step Square_Step_Rows of them deep).  A higher bank has none on that
   --  side; a lower one is stepped over like any half metre of the land.
   --
   --  **A square's stair in a corner of the zone, not at the middle of its
   --  side: a rule kept behind its switch, off** (Set_Square_Stair_Corner
   --  (True), --square-stair-corner).  It was built on John's "The path
   --  level at one corner is great, move the stair to the opposite corner
   --  instead of the center, if a stair is to be had it's to be at the
   --  corner of the zone" (2026-11-21, afternoon), read as a square's; he
   --  meant the stockyard's (the evening: "No let's go back to square stair
   --  middle, I was talking about the stockyard having the stair in the
   --  corner rather than the middle").  **A square's stair stands at the
   --  middle of its side**, as above.  With the switch on, of a square whose
   --  walls stand outside its floor (one with its walls on its own edge
   --  keeps its stair at the middle): a side that would have a
   --  stair has it at one of its two ends, the last metre of the floor
   --  along that side, its outer flank the wall of the side it meets there
   --  (as wide as it was, counted in from the floor's corner; squarely a
   --  block column wider where the floor's edge does not fall on the edge of
   --  a cell of the walking map, so that no slot is left between stair and
   --  corner).  It is judged where it stands: an end takes it if the
   --  bank there, over all the stair's width and all one way, is
   --  Square_Stair_Least_B to Square_Stair_Most_B blocks.  So a side whose
   --  path comes in level at one end has its stair at the other.  Of two
   --  ends that would both take it: the one whose
   --  corner is not a level way in already (a corner where the path of
   --  the side met there comes in level, within Retain_Over_B of the floor
   --  over a stair's width: a side banked from end to end, the next side
   --  level where they meet, has its stair at its far end from that
   --  corner, though the bank is higher there); else the one with the
   --  lower bank, and of two as high the end a walk round the square with
   --  the floor on the right comes to last on that side (the stairs of two
   --  sides banked evenly, one up and one down, then stand at corners
   --  diagonally across the square from each other).  With neither end
   --  taking it the side has none (Stairs_Lost; a side too high for one
   --  where it would stand is counted Too_High, as one too high at its
   --  middle is).  A side with one end only that takes it has it there,
   --  be that corner a level way in on the side it meets (Stairs_By_Level
   --  counts them).  One stair to a corner: two sides whose stairs fall in
   --  the same corner have the one with the lower bank there, and of two as
   --  high the one for which that end is the end named above
   --  (Stairs_Shared).  Nothing then stands at the middle of any side.
   --  Not saved: a stair is read from the ground each time, as the walls
   --  are (a square whose stairs were laid in its corners, loaded with the
   --  switch off, keeps that stone, which nothing takes up, and is built
   --  the ones at its sides' middles; and the other way about).
   --
   --  Nothing of them is kept: what each column is to be is read from the
   --  floor's level and the laid path outside it each time, and what is left
   --  to do from the blocks (what was dug level when the square was made is
   --  built up again in stone).  No wall is planned against a stretch of
   --  path still to lay (it waits), against a boulder or under a tree; rock
   --  is left as it is.  **They are built from the bank outward and dug
   --  from the path inward**: no column is raised while one beside it that
   --  is to stand higher is still lower than it is to be, and none dug while
   --  one that is to lie lower still stands over it, so that a wall half
   --  built never leaves a place a serf drops into and cannot climb out of.
   --  They are built by whoever has a place at an extra task, after the
   --  paths, and not before the fire has been lit (the hands that bring
   --  its first log are not taken for them; with no fire lit at all, from
   --  the colony's third day): stone from a stockpile (what the hearth and the houses do not
   --  want of it), else prised off a boulder within the band's reach (it
   --  looks no further for them, and does not ask again for ten minutes),
   --  carried to the wall, a stone Wall_Per_Stone blocks of it and Tamp_S
   --  seconds; the earth dug off a ledge or a stair's steps is thrown aside,
   --  and stone left over with no room in the stores is left lying.  One
   --  carrying stone to them is not left off for night or hunger.  Whoever
   --  stands at a wall's foot stands on the ground of its own block column
   --  (the walking map's floor there is the wall's top).  A sleeper's place
   --  that a wall or a stair is built on is given up, and another chosen;
   --  one left with none lies on the old ring, and keeps that place.
   --
   --  **While they are on, the square's path is brought to the floor's level
   --  a slice at a time** (the block columns across its width at one quarter
   --  metre along it: all of them within Path_Level_B of that level, or none
   --  is moved), so that a bank stands at the floor's edge, where its wall
   --  can be built, and never along the middle of the path.
   --
   --  Set_Square_Walls (False), --no-square-walls: none are built (what
   --  stands, stands), and the path is brought level column by column as it
   --  first was.  Not saved.
   Square_Lift_B        : constant := 4;   --  a lift of wall: a metre
   Square_Stair_Least_B : constant := 3;   --  a bank of so many blocks at a side's middle has a stair,
   Square_Stair_Most_B  : constant := 8;   --  and of no more than so many (2 m: a longer flight would reach the seats)
   Square_Stair_B       : constant := 4;   --  a stair's width, squarely, in block columns
   Square_Stair_Rows    : constant := 4;   --  aslant: so many diagonal rows either side of its middle one (1.6 m)
   Square_Step_Rows     : constant := 2;   --  aslant: a step is so many diagonal rows deep (35 cm)
   procedure Set_Square_Walls (On : Boolean);
   function Square_Walls return Boolean;
   --  Where a side's stair stands: at the end of the side where the square's own frame counts
   --  least along it, at its middle, at the other end.  The sides are 1 .. 4 as the strips are
   --  (along, against, left and right of its way); with the way east they are the east, west,
   --  north and south sides, and At_Low is the south end of the first two and the west end of
   --  the others.
   type Stair_Place is (No_Stair, At_Low, At_Middle, At_High);
   subtype Stair_Spot is Stair_Place range At_Low .. At_High;
   type Stair_Places is array (1 .. 4) of Stair_Place;
   --  The bank a stair would stand against at each of the three, as the path is laid (for
   --  counting them: colony_run --square-scan): whether any of it was read; Takes: a stair can be
   --  had there (all of its width against a bank of Square_Stair_Least_B to Square_Stair_Most_B
   --  blocks, all one way); Banked: so, or higher; Level: all of its width within Retain_Over_B
   --  of the floor (the path comes in level there, no wall is wanted).
   type Stair_Bank is record
      Read    : Boolean := False;
      Takes   : Boolean := False;
      Banked  : Boolean := False;
      Level   : Boolean := False;
      Up      : Boolean := False;      --  the path lies over the floor there
      Least_B : Natural := 0;
      Most_B  : Natural := 0;
   end record;
   type Stair_Sites is array (1 .. 4, Stair_Spot) of Stair_Bank;
   procedure Set_Square_Stair_Corner (On : Boolean);
   function Square_Stair_Corner return Boolean;

   --  **The square's path stepped with stone** (John, 2026-11-21: "we need to do something about
   --  having the .5m jumps in the path around the square too"; of four ways put to him, 2026-11-22:
   --  "Steps of stone", and "The only thing left to fix on the square is the path jumps").  The path
   --  round the square is brought to the floor's level a quarter metre of its length at a time,
   --  whole, where all of that quarter metre lies within half a metre of the level, and left as the
   --  land lies where it does not; so where a levelled stretch ended the path stood two or three
   --  blocks off it at once.  Of a square whose walls stand outside its floor:
   --    * **From the end of each levelled stretch the path goes up or down to the land a block a
   --      quarter metre**: the first quarter metre past the end is a step one block off the floor's
   --      level, toward the land's side of it, the next two blocks, and so on while the path there
   --      lies at least that far off and every column of that quarter metre within half a metre of
   --      the step's row (no column moves more than the half metre a path's may).  Where that ends,
   --      the path beyond is as it was.
   --    * **A step is of stone**: every block column of it across the path's width a tread of
   --      fieldstone at the step's row (what is under a tread that had to be raised is stone too),
   --      the wall builders' work, with the walls: counted with them, fetched for with them, laid
   --      in the same bouts.  The levelled stretch itself is not touched.
   --    * **Planned from the path as it is laid and from nothing else**, each time (as the walls
   --      are: nothing of it is kept): a quarter metre still to lay, or under a tree, is no step and
   --      ends a flight until it is laid, so the steps do not go by who laid which metre first.  A
   --      step is dug only with the stone for its tread in hand.
   --    * **None where two sides' paths cross** with Set_Corner_Steps off (the corner square metres
   --      were laid by whichever side's metre came first; since 2026-11-22, later, they are laid as
   --      one and are landings of the flights: below), and **none before a stair**; before the middle of
   --      a side that has no stair, only steps one and two blocks off the floor's level.  Whether
   --      a side has a stair is read from the path before its middle (a bank of three blocks or
   --      more all across): so the steps leave that reading what it was, and the stairs stand
   --      where they stood, as they stood, none lost and none made.
   --    * The walls and the strips beside a step are planned against the path as stepped.
   --  Set_Path_Steps (False), --no-path-steps: the path as it was.  Not saved.
   procedure Set_Path_Steps (On : Boolean);
   function Path_Steps return Boolean;
   --  **The corners of the square's path** (his "stick with whatever you think is best", 2026-11-22,
   --  of the corners, where 37 of the 50 jumps left lay; only of a square whose walls stand outside
   --  its floor).  **The square metre in which two sides' paths cross is laid as one**: all of it at
   --  once, when the first metre that has a column of it is laid, whichever side's that is; brought
   --  to the floor's level whole where every column of it lies within Path_Level_B of that level,
   --  and else left whole as its ground lies.  By its own columns alone, so it is the same square
   --  metre whichever side's metre comes first (a quarter metre of each side's at a time, a column
   --  of it was level or not by whichever side reached it first).  The few columns at its outer
   --  corner that no stretch reaches are laid with it.
   --  Set_Corner_Whole (False), --no-corner-whole: the corners as they were.  Not saved.
   --  **A column of two sides' strips waits for both sides' paths** (found 2026-11-22; his "Mend the
   --  issues you found").  Where the strips kept for two sides' walls meet beyond a corner of the
   --  floor, a column is of both, and is planned by what both sides' laid paths say.  Planned while
   --  one of them was still to lay, it was walled by the other alone, and that stone stood when
   --  the second path came: with their walls built when half their paths were laid, 23 of 323
   --  squares stood otherwise than built in order.  Now such a column has nothing planned, and is
   --  counted as nothing left, while a path beside it is still to lay.
   --  Set_Strip_Wait (False), --no-strip-wait: as it was.  Not saved.
   procedure Set_Strip_Wait (On : Boolean);
   function Strip_Wait return Boolean;
   --  **And a strip's column beside a rock in its path's line waits for the path that would lay it**
   --  (found 2026-12-10 by the sites' scan of squares of fifteen metres, on a grid they do not
   --  overlap on: the one square of 51 that stood otherwise with its walls built when half its paths
   --  were laid; 1206 1022 aslant).  A strip's column reads its path at the column straight out from
   --  it; where a boulder stands there it has no path to go by and none to come, and goes by the
   --  laid path nearest along that side.  But its own quarter metre of path (aslant, the columns
   --  on the other diagonal from the one straight out) may be still to lay, and laid level with the
   --  floor it takes the strip beside it with it, as path: capped with stone before, the stone
   --  stayed (two block columns of stone in the path's edge, and the quarter metre left unlevelled:
   --  Lay_Metre takes stone for ground it does not know).  And the laid path nearest along the side,
   --  read while a nearer one is still to lay, is another reading.  Now such a column has nothing
   --  planned while its own quarter metre is still to lay or within a flight's reach of one that
   --  is, or while the reading it would take may yet change (a column nearer along the side, or as
   --  near, still to lay; the one read within a flight's reach of one still to lay).  Only with
   --  Set_Strip_Wait on.
   --  Set_Strip_Rock (False), --no-strip-rock: as it was.  Not saved.
   procedure Set_Strip_Rock (On : Boolean);
   function Strip_Rock return Boolean;
   procedure Set_Corner_Whole (On : Boolean);
   function Corner_Whole return Boolean;
   --  Which of those four square metres block column (Bx, By) is of (1 to 4; 0: none, or no square
   --  with its floor's level chosen): for the tools and the checks.
   function Square_Crossing (Bx, By : Integer) return Natural;
   --  **And the steps of stone run into it and through it**: with the corners laid as one, the
   --  square metre where two sides' paths cross is one step of a flight, a landing: all its columns
   --  at one row, each a tread of stone; and a flight that comes to it along one side goes on from
   --  it along the other.  So the path round the square is one round of quarter metres and four
   --  landings, and a flight runs along it from each level one, either way, a block a step, six
   --  at the most, by the rules a flight along a side goes by (Set_Path_Steps).  A corner that is
   --  level is a level one of the round, as a quarter metre is.  Planned from the laid path alone,
   --  as every step is; not where a square's stair stands in a corner of its floor
   --  (Set_Square_Stair_Corner).
   --  Set_Corner_Steps (False), --no-corner-steps: no step where two sides' paths cross, as it
   --  was.  Not saved.
   procedure Set_Corner_Steps (On : Boolean);
   function Corner_Steps return Boolean;
   function Square_Stair_Sites return Stair_Sites;   --  (counted when asked; nothing before the hearth stands)
   --  (why a step of two blocks or more at the end of a levelled stretch of the square's path is left
   --  as it is: the quarter metre past the end is on another side's path too; it lies before a
   --  stair;
   --  its own columns lie too far apart to be brought to one row; a column of it has no laid path to
   --  read: a boulder lies on the path there, a tree stands on it, or it is still to lay)
   type Step_Bar is (At_Crossing, Before_Stair, Uneven, Unread);
   type Step_Bars is array (Step_Bar) of Natural;
   type Walls_View is record
      Stone_Left : Natural := 0;   --  blocks of stone still to lay in them
      Dig_Left   : Natural := 0;   --  blocks of earth still to dig off for them
      Columns    : Natural := 0;   --  block columns of the floor that are wall, ledge or stair
      Highest_B  : Natural := 0;   --  the highest bank walled, blocks
      Lifts      : Natural := 0;   --  the most lifts in one wall (2 or more: set back)
      Stairs     : Natural := 0;
      Too_High   : Natural := 0;   --  sides whose bank is too high for a stair
      Stair_At   : Stair_Places := [others => No_Stair];   --  where each side's stands
      Stairs_Lost   : Natural := 0;   --  sides that would have one at their middle and take none at either end
      Stairs_Shared : Natural := 0;   --  sides whose stair is another side's, in the corner the two meet at
      Stairs_By_Level : Natural := 0; --  stairs in a corner where the path of the side met there comes in level
      Unready    : Natural := 0;   --  edge columns whose path beside them is still to lay
      --  Of a square whose walls stand outside its floor (Outside): the rings kept outside each side
      --  when it was founded, and the most lifts the path as laid asks of each (where the two differ
      --  the strip is too wide there, or too narrow); columns of wall that stand steeper than a ring
      --  a lift for want of rings; edge columns of the floor whose bank is left earth for want of a
      --  strip; and columns of the floor that are stone and neither a stair's step nor the earth
      --  beside one (none, if all is well).
      Outside    : Boolean := False;
      Strip      : Square_Strips := [others => 0];
      Need       : Square_Strips := [others => 0];
      Short      : Natural := 0;
      Unwalled   : Natural := 0;
      Inside     : Natural := 0;
      Capped     : Natural := 0;   --  columns of a strip that are no wall's: capped with stone at the path's level
      Strip_Zoned : Natural := 0;  --  columns of a strip that are some zone's ground (none: a strip is nobody's to zone)
      --  (the square's path stepped with stone: block columns of its path that are still to be made a
      --  step, or have their tread still to lay; and the quarter metres of path they are of)
      Path_Steps  : Natural := 0;
      Step_Slices : Natural := 0;
      Steps_Barred : Step_Bars := [others => 0];   --  jumps at a levelled stretch's end left as they are, by why
   end record;
   function Square_Walls_State return Walls_View;   --  (counted when asked; nothing before the hearth stands)
   function Walls_Left return Natural;              --  blocks of stone still to lay, as the band last counted
   procedure Build_Walls_Now (Most : Natural := Natural'Last);   --  on the spot, the stone from nowhere (a scripted
                                                    --  square); Most: so many blocks of stone at the most, in one bout
   --  The plan, column by column, for looking at it: each block column of
   --  the square's floor with the row its top is to be brought to and the
   --  lowest row of it that is to be stone (Top + 1: none), and the floor's
   --  level.  (Nothing before the hearth stands.)
   procedure For_Wall_Plan
     (Visit : not null access procedure (Bx, By, Top, Stone, Level : Integer));

   ------------------------------------------------------- housing

   --  Housing is a zone the player marks along a path, as a stockpile is
   --  (two corners; fill, snap, terminate).  That is all the player does:
   --  which lot, which house, for whom and when are the band's own.
   --
   --  Everyone without a home asks for one, a hovel each.  A hovel is begun
   --  for a person (it is theirs from its first block), only so many at
   --  once: as many as there are foresters to build them, and one even with
   --  none.  It is given the free frontage nearest the homestake along any
   --  path a housing zone lies on: a lot Lot_M along the path and Lot_M
   --  back, no two overlapping, the house (Castle.Buildings.Design: its
   --  size, door and windows from its own seed) square to the block grid,
   --  its front wall half a metre to a metre off the path's edge and its
   --  door toward the path; on a slanting path it steps back until it is
   --  clear.  Its walls and the bank round them have to lie wholly on the
   --  zone's ground, on ground that falls no more than a metre.
   --
   --  Builders come from the foresters.  A forester takes a house that has
   --  no builder (the best at building first), and is its builder until it
   --  stands: nobody is appointed, and no skill is asked yet.  It makes the
   --  ground ready a square metre at a time (the pad under the walls level,
   --  a bank Apron_B wide feathered round it, what grows there cut; the
   --  earth dug off fills the hollows and the rest is thrown aside on the
   --  lot), then lays the blueprint block by block in its order (the floor,
   --  the walls course by course, the gables, the roof), Lay_Blocks to a
   --  bout of Lay_S seconds, from what it has carried there: a log from the
   --  stockpile makes Planks_Per_Log blocks of plank or timber, a sheaf of
   --  straw Thatch_Per_Sheaf of thatch.  What a house takes is counted from
   --  its blueprint, and what its zone's houses are still short of is asked
   --  of the stores (the zone's rows of the demand table), so foresters
   --  fell and porters cut straw for it.  Building never takes the logs the
   --  camp's fire burns in a day, nor those its seats and hearth still
   --  want.
   --
   --  Reversion: a builder with nothing to build with (no wood in store
   --  that building may take, or no straw when the roof is next) goes on as
   --  the forester it is, and comes back to its house when there is some.
   --  Building is its own work, not an extra task: it counts against no
   --  limit, and the camp's building and the paths come first for it as
   --  for anyone.
   --
   --  When a house stands its owner lives there: it sleeps in it, not by
   --  the fire, and asleep under its own roof it is not cold in winter.  A
   --  house whose owner dies goes to the next without one.
   --
   --  At most Most_Builders foresters are builders at once (John,
   --  2026-11-17: "let's limit the number of builders that can be promoted
   --  to four"): a fifth forester fells, and no more houses are begun at
   --  once than there can be builders for.  Set_Builders (0), --builders 0:
   --  no limit, as before.  Saved with the colony.
   Most_Builders : constant := 4;
   procedure Set_Builders (N : Natural);
   function Builders_Most return Natural;   --  0: no limit
   --  Build in pairs, up to four at a large site. One worker takes
   --  the ladder or operates the hoist. Others start the next project.
   --  All count against the player's builder limit. The lowest member
   --  number still assigned leads, so another can take over immediately.
   --  Assignment is saved in each member's Site. These comparison
   --  switches are scenario rules only. --no-work-crews restores help
   --  only on large jobs after all free plots have a builder.
   --  --no-build-help disables both forms of help.
   procedure Set_Work_Crews (On : Boolean);
   function Work_Crews return Boolean;
   --  Builders seat and recover planks on a compacted pad.
   procedure Set_Floor_Boards (On : Boolean);
   function Floor_Boards return Boolean;
   Help_Over_B : constant := 6_000;
   Help_Most   : constant := 3;
   procedure Set_Build_Help (On : Boolean);
   function Build_Help return Boolean;
   function Helping (I : Positive) return Boolean;      --  it builds a house that another, of a lower number, builds too
   function Builders_At (H : Positive) return Natural;  --  the living whose house to build that is
   --  **A piece of a site's ground is worked from beside it** (John,
   --  2026-11-23: "the builder is standing on the blocks their placing and
   --  when the place them they fall through, maybe extend their reach a
   --  little bit").  A builder stood on the square metre it made ready: the
   --  earth it filled in closed over its feet, and the earth it dug off left
   --  it standing in the air.  It stands beside the square metre now, within
   --  Site_Reach_M of the middle of the work, on ground that is not of that
   --  piece: for choice ground with no work left in it (what is made already,
   --  or lies outside the site), and of that the nearest to where it stands.
   --  Where no such place can be got to, on the piece as before; and whoever
   --  is left standing in a column that earth was filled into stands on the
   --  earth, not in it.  Set_Reach_Out (False), --no-reach-out: on the piece,
   --  as before.  Not saved.
   Site_Reach_M : constant := 1.75;
   procedure Set_Reach_Out (On : Boolean);
   function Reach_Out return Boolean;
   function Stood_On_Fill return Natural;   --  times someone was stood on earth filled in round it (a measure, not saved)
   --  **A storehouse's ground is worked there and back** (the same message:
   --  "on top of that they walk back and fourth like a typewriter instead of
   --  a zigzag").  Its ground is made ready outward from the foot of its way
   --  in, by how far each square metre is to walk from there (Yard_Order):
   --  every row of that order was begun at the same end, and its builder
   --  walked the length of the row back to begin the next (four to six
   --  metres between one square metre and the next, counted at six
   --  stockyards).  The rows are a metre of that order deep now, and within a
   --  row the square metre nearest to where its builder stands is next: a row
   --  is begun where the last one ended.  The order of the rows is as it
   --  was, so what is dug has its way out as before.  A hovel's ground was
   --  worked so already (the nearest of the row nearest its path).
   --  Set_Zigzag (False), --no-zigzag: each row from the same end, as before.
   --  Not saved.
   procedure Set_Zigzag (On : Boolean);
   function Zigzag return Boolean;
   --  Start at the door of a turned house. Test the way out of a
   --  foundation cut from the actual end of the walk. Disable only to
   --  replay older digs, which tested the proposed square. Not saved.
   procedure Set_Door_First (On : Boolean);
   Lot_M            : constant := 7.0;
   Retain_Over_B    : constant := 1;      --  a rise or a fall of more than this many blocks at the edge of a
                                          --  house's ground is held by a wall of stone (John: "if its over .25m")
   Wall_Per_Stone   : constant := 16;     --  blocks of wall or stair a stone from the stockpile makes
   Planks_Per_Log   : constant := 96;     --  blocks of plank or timber a log makes
   Thatch_Per_Sheaf : constant := 64;     --  blocks of thatch a sheaf of straw makes
   Lay_Blocks       : constant := 16;     --  blocks laid in a bout: a square metre
   Trim_S           : constant := 2.0;    --  seconds a bout of trimming a roof takes (as many blocks: lighter work)
   Lay_S            : constant := 5.0;    --  seconds a bout
   Build_Reach_M    : constant := 2.5;    --  a block is laid from this near, across the ground
   Reach_Slack_M    : constant := 0.5;    --  (and a bout goes on to blocks this much further off)
   Stand_Off_B      : constant := 3.5;    --  a builder stands this many blocks clear of a wall it is laying,
   Stand_In_B       : constant := 3.0;    --  and inside the house only for what is this far in from every wall;
   Stand_Near_M     : constant := 1.2;    --  its way there may end this near the place chosen
   Bed_In_B         : constant := 4;      --  the owner's bed: this many blocks in from the left and the back wall
   Home_M           : constant := 1.5;    --  it is at home within this of its bed
   Max_Houses       : constant := Max_Members;
   Max_House_Blocks : constant := 24_576; --  blocks to a blueprint (its roof's trimming among them; a storehouse's
                                          --  yard: the largest stockyard's comes to some 17,000)
   Max_Fronts       : constant := 2_048;  --  frontages looked at for a lot (a metre of path, either side, each)
   Max_Site_Patches : constant := 1_134;  --  square metres of a building's ground, at most (its own and what it
                                          --  reaches over to a neighbour's)

   --  A trade is earned, not given: taken up by someone whose job leads to
   --  it when there is work for it, and left for that job when there is
   --  not.  The builder is the first.  (Saved by position.)  Which job leads
   --  to a trade, the skill it is taken up by and the building it waits for
   --  are one table read from its row of his design document: Castle.Job_Ladder
   --  (until 2026-12-09 a constant here that nothing read, and the names of
   --  the jobs and skills written where each was used).
   type Trade_Kind is (No_Trade, Builder, As_Stockman, As_Carpenter, As_Stockhand, As_Fisher);
   function Trade_Of (I : Positive) return Trade_Kind;   --  Builder: it has a house to build; As_Stockman:
                                                         --  the storehouse's stockman; As_Carpenter: its carpenter
   function Site_Of (I : Positive) return Natural;       --  the house it is building (0: none)
   function Home_Of (I : Positive) return Natural;       --  its house (0: none: a house is nobody's until it stands,
                                                         --  and is then drawn for by lot among those without one)
   function Housed (I : Positive) return Boolean;        --  it has one
   function At_Home (I : Positive) return Boolean;       --  and it is inside it
   function Homeless return Natural;                     --  the living whose house does not stand

   --  Housing is marked along a path (John, 2026-11-12: "make the area fixed
   --  distance from the path that will fit a hovel, and then they can pull
   --  it along the path to the desired length, and if they intersect with
   --  another habitation zone let them overlap and just combine the entire
   --  zone ... don't let them go farther than 7 blocks from the end or turn
   --  of a path").  First values, his to tune:
   Housing_Deep_M : constant := 9.5;     --  how far back from a path's edge housing reaches, beside a path that
                                         --  runs with the block grid (beside one that runs aslant, more: this
                                         --  times the sum of its way's two parts, 13.4 m at 45 degrees).  It is
                                         --  what the largest hovel takes on ground that falls 2 m across it,
                                         --  below its path: stood back for a stair of eight steps to its door
   Housing_Past_B : constant := 7;       --  block columns past an end or a turn of its path that it may reach
   Housing_Snap_M : constant := 12.0;    --  it is begun within this of a path, on the side it is begun on
   Housing_Long_M : constant := 60.0;    --  one pull along a path goes this far at most (pull again from its end)
   Run_Straight   : constant := 0.9986;  --  two stretches of path are one straight run within 3 degrees (the cosine),
   Run_Joint_M    : constant := 0.3;     --  their ends this near

   procedure Zone_Housing (X0, Y0, X1, Y1 : Float; Lots : out Natural);
   --  Housing begun at (X0, Y0) and pulled to (X1, Y1) (metres): a strip
   --  along the straight run of the path nearest the first point, on the
   --  side of it that point is on, from the path's edge Housing_Deep_M
   --  back, as long as from the one point to the other along the path.
   --  All of it that is free ground is taken, whether or not a hovel fits
   --  on it by itself; a housing zone it overlaps or touches is combined
   --  with it into one (Housing_Joined: how many were).  The lots of the
   --  houses still to begin are laid out anew, there and on all the other
   --  housing (it is done here, and when a path is laid: never while the
   --  band is at its work).  Lots: how many of them lie on this zone.  The
   --  next hovel in turn is never passed over for one that would fit: if it
   --  fits nowhere, no more are laid out (Lots_Short) until there is more
   --  housing or another path.  Refused (Housing_Refusal says
   --  why, "" if it was not): with no path within Housing_Snap_M of where
   --  it was begun, with no free ground in the strip, or too far from the
   --  stake.
   procedure Zone_Housing_Inside (X, Y : Float; Lots : out Natural);
   --  Housing of all the ground inside a round of paths (John, 2026-11-12:
   --  "it would be nice if player had a fill option for closed loop
   --  paths"): from the point (metres) out over free ground, a block at a
   --  time, until paths, other zones and whatever stands have stopped it on
   --  every side.  Housing it meets is combined with it, and the lots are
   --  laid out anew, as for a strip.  Refused (Housing_Refusal) where the
   --  ground is not closed round (it runs on as far as a lot can be worked
   --  out over, Max_Plan_B block columns across with the point in the
   --  middle, or to ground that is not in), where no path lies beside it,
   --  begun on a path, a zone or something standing, or too far from the
   --  stake.  It is as deep as the paths lie apart: the fixed depth of a
   --  strip and its seven blocks past a turn are a strip's rules, not its.
   function Plan_Housing_Inside (X, Y : Float; Count : Boolean := True) return Lot_Plan;
   --  What that would give, with nothing changed.

   --  Housing pulled with its path (John, 2026-11-20: "when the player
   --  starts laying the habitation what we are chaning with the zone right
   --  now is that it will include the path with the zone placement, it will
   --  allow either an overlap, extension, or intersection with an existing
   --  path"; and of its rows: "Housing on one side, if they want both sides
   --  they can lay down the zones twice. OR we can allow the player to
   --  select a double or single row?").
   --
   --  The player gives two points, where it was begun and where it was
   --  pulled to, and which rows.  Pull_Line reads the two points, once, for
   --  whoever shows it and whoever orders it:
   --
   --  Along a path.  Begun within Housing_Snap_M of a path, pulled the way
   --  that path runs (the nearest of the eight ways to the pull is the
   --  path's own, either way along it) and beside some of it (not all of
   --  the pull lies past one of its ends), it is housing along that path,
   --  as Zone_Housing's is for the same two points: nothing is laid where
   --  the path lies (an overlap).  Pulled past an end of that path by
   --  Path_Line_Least_M or more, the path goes on from its end as far as
   --  the pull went, to a whole number of blocks (an extension), and the
   --  housing with it.  (Begun on another path, one that runs another way,
   --  it is a line of its own from there: a street off that path.)
   --
   --  A line of its own.  Begun elsewhere, or pulled another way, its path
   --  is a line as the path tool draws one: from Path_Line_Start of where
   --  it was begun (on a path's middle line, at a path's end, or the corner
   --  of blocks nearest) to Path_Line_End of where it was pulled to (one of
   --  the eight ways; up to a path it comes to, or across one: an
   --  intersection), Housing_Long_M at the most.  What of that line a path
   --  lies along already is not laid again.
   --
   --  The housing is Zone_Housing's strip along that line, on the rows
   --  asked: the side it was begun on, the other, or both.  Begun on the
   --  line itself, the side begun is the left of the way it was pulled; or
   --  the right, where the left can take no housing and the right can
   --  (along a side of the square the colony was founded on, the side off
   --  its floor).
   --
   --  Where its path would run through housing already zoned, the housing
   --  gives way: the block columns under the path are no zone's any more,
   --  and the lots still to begin are laid out anew (so a street can leave
   --  a street that has housing along both its sides).  Not through the
   --  lot of a hovel begun or standing, nor through any other zone, nor the
   --  lord's cart: there it is refused (Pull_Refusal), as it is where no
   --  row asked can be zoned (for Housing_Refusal's reasons), and nothing
   --  is laid.  The path tool is as it was: a path alone goes round zones.
   --
   --  Nothing of it is saved that was not: its path is paths, its rows
   --  housing zones like any.
   type Pull_Rows is (Side_Begun, Other_Side, Both_Sides);
   type Pull_View is record
      Ok         : Boolean := False;          --  it was pulled far enough to be a line
      Begun, Pulled_To : Vec3 := (0.0, 0.0, 0.0);   --  the two points it was read from
      Along_Path : Boolean := False;          --  along a path that is there (else a line of its own)
      From, To   : Vec3 := (0.0, 0.0, 0.0);   --  its path's middle line, the way it was pulled
      Begun_Left : Boolean := True;           --  the side it was begun on is the left of that way
      New_Path_M : Float := 0.0;              --  of that line, what no path lies along yet
   end record;
   function Pull_Line (Begun, Pulled_To : Vec3) return Pull_View;
   --  The pull as it is read, once: whoever shows it and whoever orders it
   --  hand what this gives to the two below (which side is the side begun
   --  can take a look at both rows to say).
   function Plan_Housing_Pull (Line : Pull_View; Begun_Side : Boolean; Count : Boolean := True) return Lot_Plan;
   --  What one row of it would take (the side it was begun on, or the
   --  other), with nothing changed: the plan's ground is Planned_Run_At;
   --  Cells, with Count, the hovels it would hold.
   type Housing_Outlook is record
      Waiting   : Natural := 0;   --  households without a finished home
      Under_Way : Natural := 0;   --  places for them in homes being built
      Plots     : Natural := 0;   --  unstarted lots across all streets
      Missing   : Natural := 0;   --  households needing more land
      At_Limit  : Boolean := False;
   end record;
   function Housing_Now return Housing_Outlook;
   type Home_Outline is record
      Walls : Lot_Corners := [others => (0.0, 0.0, 0.0)];
      Door  : Vec3 := (0.0, 0.0, 0.0);
      Bay   : Castle.Buildings.Bay_End := Castle.Buildings.No_Bay;
   end record;
   type House_Outlines is array (1 .. Max_Houses) of Home_Outline;
   type Housing_Survey is record
      Ready   : Boolean := False;
      Rows    : Natural := 0;
      Prior   : Natural := 0;
      Outlook : Housing_Outlook;
      Homes   : House_Outlines;    --  1 .. Outlook.Plots, in building order
   end record;
   --  Read both sides together, including the effect of the path on old
   --  lots. This uses the planning workspace like Plan_Housing_Pull.
   function Survey_Housing (Line : Pull_View; Rows : Pull_Rows) return Housing_Survey;

   procedure Pull_Housing (Line : Pull_View; Rows : Pull_Rows; Lots : out Natural);
   --  Its path planned for the band to lay (laid, with the band's labour
   --  off) and its rows zoned. Lots counts the unstarted houses in the
   --  resulting zones, counting a zone shared by both rows only once.
   function Pull_Refusal return String;       --  why the last of those two was refused ("" if it was not)
   function Pull_Path_M return Float;         --  metres of path the last Pull_Housing added
   function Pull_Gave_Way return Natural;     --  block columns of housing that gave way under them
   function Pull_Rows_Zoned return Natural;   --  and how many of its rows it zoned (0 .. 2)
   --  Ground taken out of the housing again (John, 2026-11-17: "Add away to
   --  delete parts of a zone, and if a structure exists, mark a structure
   --  for razing").  Every block column of housing in the box (corners, in
   --  either order) is no zone's any more, and the lots of the hovels still
   --  to begin are laid out anew on what is left.  A hovel begun or
   --  standing any of whose lot is in the box keeps its lot zoned and is
   --  marked for razing (Marked): Columns, Marked say how much and how
   --  many.  Mark_Hovel sets or lifts it (a storehouse is never
   --  marked); Hovel_At: the hovel whose lot holds a point (0: none).  A
   --  zone all of whose ground is gone stays in the list with no ground, and
   --  is the next housing zoned.  Saved (the mark with its house, blob 31).
   --  Since his answer of 2026-11-19 ("limit razing buildings to unowned,
   --  this happens when a serf passes to a new job and they house somewhere
   --  else, for example when the farm is built"): only a hovel nobody owns
   --  is marked (one still being built is nobody's yet; a standing one is
   --  nobody's when its owner has died, and later when its owner houses
   --  elsewhere); a hovel lived in that is in the box keeps its lot and is
   --  left as it is (Unzone_Lived_In: how many, at the last Unzone_Housing).
   --  And a marked hovel is taken down: it is nobody's to draw, asks the
   --  stores for nothing, and a builder (as for a house to build) stands
   --  before its door and takes its blueprint's blocks off, the last laid
   --  first, twice a bout's laying to a bout; what they took lies at the
   --  site, and when nothing stands half of that goes to the stores, the
   --  hovel leaves the list (every house after it a number lower) and its
   --  lot leaves the zone.  Its beaten floor and the ground made for it
   --  stay as ground.  The mark lifted meanwhile, it is built up again from
   --  what lies there.  Razed, Razed_Came_Back: measures, not saved.
   function Unzone_Lived_In return Natural;
   function Razed return Natural;
   function Razed_Came_Back (K : Item_Kind) return Natural;
   procedure Unzone_Housing (X0, Y0, X1, Y1 : Float; Columns : out Natural; Marked : out Natural);
   procedure Mark_Hovel (H : Positive; On : Boolean);
   function Hovel_At (X, Y : Float) return Natural;
   function Housing_Refusal return String;   --  why the last Zone_Housing or Plan_Housing was refused ("" if it was not)
   function Housing_Joined return Natural;   --  the housing zones the last Zone_Housing was combined with
   function Lot_Count return Natural;        --  the lots laid out for houses not yet begun, on all the housing
   function Lot_At (K : Positive) return Lot_Corners;
   function Lot_Drawn_At (K : Positive) return Lot_Corners;   --  (its walls' corners where the house is to be drawn)
   --  The walls' outer corners, on the ground, of the house lot K is laid
   --  out for (K in 1 .. Lot_Count, in the order they will be begun).
   function Lot_Turn (K : Positive) return Integer;
   --  The eighth of a turn the house of lot K is to be drawn by (Set_House_Turn): 1, -1, or 0.
   function Lot_Design (K : Positive) return Castle.Buildings.House;
   --  The house lot K is laid out for, whole (for the checks: a lot comes
   --  back from a save the very house it was laid out as, its timbers too).
   function Lots_Short return Boolean;       --  the next hovel in turn fits nowhere on the housing there is
   function Room_Short return Boolean;       --  and someone is without a house with none being built for them
   function Plan_Housing (X0, Y0, X1, Y1 : Float; Count : Boolean := True) return Lot_Plan;
   --  What that zoning would give, with nothing changed (Cells: the hovels
   --  it would hold, if Count: they are counted by placing them, which is
   --  many times the cost of the strip's ground, so whatever shows a pull
   --  every frame asks without).

   --  A ladder for the roof (John, 2026-11-12: "serfs building spend a lot
   --  of time walking around the house thatching, can we have them construct
   --  a ladder in the stockpile, and use the ladder to thatch roofs, that
   --  would be cool").  First rules and values of mine, his to tune.  When a
   --  house's roof is next, its builder gets a ladder: one left standing at
   --  a hovel that is built, else one from a stockpile, else it makes one,
   --  at the stockpile, of Ladder_Wood logs that building may take
   --  (Ladder_S seconds, at its rate of building).  It carries it to the
   --  house and stands it under the eave of the slope that is next, at that
   --  wall's middle (clear of the door), and from the ladder a bout is laid
   --  with no walking: every block of that slope is within its reach.  When
   --  the other slope is next it carries the ladder round.  Trimming is done
   --  from it the same way.  The log is asked of the stores with the
   --  house's timber, from the day the house is begun; with none there that
   --  building may take when the roof comes, its builder goes and fells for
   --  it as the forester it is (Ladder_Fells_Most trees at the most).  With
   --  no ladder to be had and no wood for one after that, and where a ladder
   --  cannot be stood or got to, the roof is thatched from the ground as it
   --  was.  A ladder left at a hovel that stands goes
   --  to the next roof that wants one, or back to a stockpile while there
   --  is room there.  A ladder is in one place at every moment: stored,
   --  carried, or standing at a house (one carried by somebody who dies is
   --  lost with the rest of its load).  Two builders at two roofs want a
   --  ladder each.  Set_Ladders (False), --no-ladders: every roof from the
   --  ground, as it was.
   Ladder_Wood : constant := 1;       --  logs a ladder is made of
   Ladder_S    : constant := 20.0;    --  seconds it takes to make
   Ladder_Fells_Most : constant := 2; --  trees a builder goes to fell for want of that log, before it thatches from the ground
   Ladder_M    : constant := 2.0 * Castle.Construction.Half_Ladder_M;     --  its length (drawn)
   procedure Set_Ladders (On : Boolean);
   function Ladders return Boolean;
   function Ladders_Made return Natural;             --  all told
   function Ladders_Lost return Natural;             --  with whoever carried them, all told
   function Ladders_Standing return Natural;         --  at houses now
   type Ladder_View is record
      Standing : Boolean := False;
      Side     : Natural := 0;                       --  the eave it is under: 1 front, 2 back, 3 left, 4 right
      Foot     : Vec3 := (0.0, 0.0, 0.0);            --  on the ground, where its builder stood it
      Top      : Vec3 := (0.0, 0.0, 0.0);            --  where it leans: the eave, or over it where its foot
                                                     --  stands high (never flatter than Ladder_Lean)
   end record;
   Ladder_Lean : constant := 1.3;                    --  it rises at least this much for each metre out
   function Ladder_At (H : Positive) return Ladder_View;   --  house H's
   --  One ladder per house. During the lift the carrier and both rails
   --  use the house's frame. A new job can reverse a pickup in place.
   Ladder_Lift_Ticks : constant := Tick_Hz * 3 / 2;
   function Handling_At (I : Positive) return Natural;  --  house, or 0
   function Ladder_Lift (I : Positive) return Float;    --  shoulder 0, eave 1
   Climb_Step_Ticks : constant := 6;
   --  Unfold the bay before mounting the first rung. Reverse the
   --  same clock to pack it, even after a change of job. Both feet
   --  stay down until the deck is seated and the stays are pinned.
   Scaffold_Setup_Ticks : constant := Tick_Hz * 3;
   --  One portable bay travels between the shared tool rack and the
   --  upper wall. The stored, carried and planted views are exclusive.
   procedure Set_Scaffold_Trips (On : Boolean);
   procedure Set_Scaffold_Decks (On : Boolean);
   function Scaffold_Wing (I : Positive) return Castle.Construction.Scaffold_Side;
   function Scaffold_Offset (I : Positive) return Float; --  metres along the planks from the ladder
   function Scaffold_Walking (I : Positive) return Boolean;
   function Stored_Scaffold return Castle.Construction.Scaffold;
   function Carrying_Scaffold (I : Positive) return Boolean;
   function Scaffold_Held (I : Positive) return Float;
   function Scaffold_Stride (I : Positive) return Float;
   function Scaffold_Bearing (I : Positive) return Vec3;
   function Scaffold_Of (I : Positive) return Castle.Construction.Scaffold;
   function Scaffold_Opening (I : Positive) return Float; --  folded 0, pinned 1
   function Scaffold_Phase (I : Positive) return Float;
   function Ladder_Site (I : Positive) return Natural;
   function Climb_Phase (I : Positive) return Float;    --  0 at the foot, 1 with both boots on the work rung
   function Changing_Rungs (I : Positive) return Boolean;
   function Climbing_To_Work (I : Positive) return Boolean;   --  on the way up, never descending
   function Aloft (I : Positive) return Boolean;           --  it is up a ladder, at a roof
   function Shown_At (I : Positive) return Vec3;
   --  Where member I is to be seen: Where (I), or on its ladder's rungs.

   type House_Phase is (Ground, Flooring, Framing, Walling, Roofing, Trimming, Yard, Standing);
   --  (Yard: a storehouse's yard, after its roof)
   type House_Wait is (Not_Waiting, For_A_Builder, For_Wood, For_Straw, For_A_Way, For_Stone);
   --  The two wall beds leave space between them for the children.
   type Child_Bed is record
      Resident : Natural range 0 .. Max_Members := 0;
      Made : Boolean := False;
   end record;
   type Child_Beds is array (1 .. 2) of Child_Bed;
   function Child_Bed_At (H, Place : Positive) return Vec3;
   --  Local direction from pillow toward the foot and the wall shelves.
   function Bed_Axis (H : Positive) return Vec3;
   function Bed_Tuck_M (H : Positive) return Float;
   function Has_Residents (H : Positive) return Boolean;
   function Homes_Needed return Natural;    --  households still without a roof
   type House_View is record
      Kind    : Castle.Buildings.Building_Kind := Castle.Buildings.Hovel;
      Zone    : Natural := 0;
      Lumber_Camp : Boolean := False;
      Bay : Castle.Buildings.Bay_End := Castle.Buildings.No_Bay;
      Fitted : Boolean := False;
      Bunkmate : Natural := 0;
      Second_Bed : Vec3 := (0.0, 0.0, 0.0);
      Has_Second_Bed : Boolean := False;
      Middle_Beds : Child_Beds;
      Owner   : Natural := 0;                 --  whose it is (0: nobody's just now)
      Builder : Natural := 0;                 --  who is building it (0: nobody)
      Phase   : House_Phase := Ground;
      Blocks  : Natural := 0;                 --  its blueprint's blocks,
      Placed  : Natural := 0;                 --  and those laid
      Takes   : Per_Kind := [others => 0];    --  what it takes all told: wood in logs, straw in sheaves
      Got     : Per_Kind := [others => 0];    --  and what has been carried to it
      Waits   : House_Wait := Not_Waiting;    --  what its building waits for
      Corner  : Lot_Corners := [others => (0.0, 0.0, 0.0)];
      --  its walls' outer corners on the ground: front left, front right, back right, back left
      Door    : Vec3 := (0.0, 0.0, 0.0);      --  on the ground just outside its door (a storehouse's: before the
                                              --  middle of its front, wherever its stockyard's way in is)
      Way     : Natural := 0;                 --  how far its door is from the path it faces (block columns),
      Rise    : Integer := 0;                 --  and how far its floor lies above the path's ground there (rows);
                                              --  a storehouse's: of its stockyard's way in, where that is
      Bed     : Vec3 := (0.0, 0.0, 0.0);      --  where its owner sleeps
      Top_Z   : Float := 0.0;                 --  the height of its ridge (metres)
      Has_Bed : Boolean := False;             --  a bed of straw has been made in it (at Bed, lying back toward its door)
      Reach_L : Natural := 0;                 --  how far its ground reaches past its own yard to its left (seen
      Reach_R : Natural := 0;                 --  from its path) and to its right, to meet the ground of a house
                                              --  begun before it (block columns; 0: it does not, or they touch)
      Marked  : Boolean := False;             --  the player has marked it for razing (Unzone_Housing, Mark_Hovel)
      Turn    : Float := 0.0;                 --  angle in radians about Pivot, zero when drawn as it stands
      Turn_Ground : Boolean := False;         --  and its ground is made where it is drawn (Set_Turn_Ground)
      Drawn   : Lot_Corners := [others => (0.0, 0.0, 0.0)];   --  Corner as it is drawn (one not turned: Corner),
      Drawn_Door : Vec3 := (0.0, 0.0, 0.0);   --  and Door
      Pivot   : Vec3 := (0.0, 0.0, 0.0);      --  usually the doorway, the centre for a fitted fisher's hut
      Walk          : Boolean := False;       --  it is one that is walked where it is drawn (such a storehouse; a
                                              --  hovel placed turned since 2026-11-20): what is said of its inside
                                              --  (Bed) is said where it is drawn
      Yard_Turned   : Boolean := False;       --  a storehouse drawn turned, its yard laid out along its path
      Walked_Drawn  : Boolean := False;       --  and the feet go by it as it is drawn (its walls and roof are up):
                                              --  who is in it is where it is seen
      People_Turned : Boolean := False;       --  who is within its walls as they stand, and its builder about
                                              --  them, is drawn through its turn: of one walked as it stands,
                                              --  always; of one walked where it is drawn, until it is (a hovel's
                                              --  builder; a storehouse's while its frame, walls and roof go up)
   end record;
   function House_Count return Natural;
   --  Read the design as built, including the bay, openings and
   --  timber choices. The runner can price the work independently.
   function House_Design (K : Positive) return Castle.Buildings.House;
   function House_At (K : Positive) return House_View;   --  K in 1 .. House_Count
   --  How far on zone Z's granary is, for whoever looks at it or at its farmstead.
   type Granary_Stage is
     (Not_Ordered,
      Clearing,                                             --  its ground: what lies there is carried off it first
      Raising,
      In_Use,
      Emptying,                                             --  ordered down: what it holds is carried out first
      Coming_Down);
   type Granary_View is record
      House : Natural := 0;
      Stage : Granary_Stage := Not_Ordered;
      Stuck : Boolean := False;                             --  (clearing or emptying: no place has room for it)
      Places, Taken : Natural := 0;                         --  its own places, those of them something lies in,
      Holds : Per_Kind := [others => 0];                    --  and what does
   end record;
   function Granary_At (Z : Positive) return Granary_View;
   --  A tick observer needs only the build and material counts, without
   --  computing a house's corners, beds and reasons for waiting.
   type Site_View is record
      Builder, Placed : Natural;
      Lying : Per_Kind;  --  blocks' worth delivered but not yet laid
      Built : Boolean;
      Frame : Castle.Construction.Gable := Castle.Construction.No_Gable;
      Spare_Wood, Spare_Straw : Natural := 0;
      --  Of Lying, the blocks to show on the camp floor after setting
      --  aside the next piece. No stock changes hands for this view.
   end record;
   function Site_Progress (H : Positive) return Site_View;  --  H in 1 .. House_Count
   type Site_Stack is record
      Bed : Stack_Bed;
      Ready : Boolean;  --  the ground has been made here and is still clear
      Blocks : Natural; --  delivered and still available for this phase
   end record;
   function Site_Stack_At (H : Positive; Kind : Castle.Piles.Goods) return Site_Stack;
   --  A hovel beside a path at 45 degrees is turned to it (John, 2026-11-19:
   --  "can't we just \"detatch\" the entire building and rotate it?"; the
   --  third step of it).  When a hovel is placed, the path nearest its
   --  doorway is looked at: if that runs at 45 degrees with its middle line
   --  through corners of blocks, the hovel is to be drawn turned an eighth
   --  of a turn about the middle of its doorway, the way that lays its
   --  front along the path (House_View.Turn; kept with the house, saved).
   --  Nothing else of the colony goes by it: the house stands square on the
   --  grid where it was placed, and is built, walked and lived in there.
   --  Set_House_Turn (False), --no-house-turn: no house is turned.  Saved.
   procedure Set_House_Turn (On : Boolean);
   function House_Turn_On return Boolean;
   --  **The ground of a hovel drawn turned** (the rest of that step, the same
   --  day).  The house stands square on the grid and is drawn swung about its
   --  doorway, so half of it is drawn off the ground it stands on.  With this
   --  on (the default), a hovel placed turned has its ground made where it is
   --  drawn as well: the block columns under it as drawn, and two round them,
   --  are of its site (brought to its pad's level, cleared of what grows and
   --  of boughs as high as its ridge, walled where the land beside stands
   --  over or under) and of its lot (no other house's lot or ground comes
   --  there, and where they are not its zone's free ground it is not placed);
   --  the fall of the ground is looked at under its walls as drawn too; its
   --  floor of beaten earth is laid under it as drawn, not under its walls as
   --  they stand (Castle.Buildings.Blueprint); and it reaches its ground to
   --  no neighbour's.  Fixed for a house when it is placed, and saved with
   --  it: a house placed with this off, or loaded from a blob before 37,
   --  keeps the square ground it has.  Set_Turn_Ground (False),
   --  --no-turn-ground: as before it (the colony's doing is then line for
   --  line what it is with no house turned).  Saved.
   procedure Set_Turn_Ground (On : Boolean);
   function Turn_Ground return Boolean;
   --  **Who walks keeps off the ground a turned hovel is drawn on.**  Its
   --  walls stand elsewhere, so nothing there stops a step: somebody crossing
   --  its yard was drawn walking through it.  With this on (the default), the
   --  ground under a hovel that stands with its ground made where it is
   --  drawn, less its walls' own place and the way out from its door, is
   --  walked at a tenth of the pace (Castle.Nav.Set_Kept): a way round is
   --  taken wherever there is one, and whoever has business there (a ladder
   --  left at its eave) still gets there.  From when it stands until it is
   --  marked to be razed: its builder works there before.  Set_Keep_Off
   --  (False), --no-keep-off: nothing is kept off.  Saved.
   procedure Set_Keep_Off (On : Boolean);
   function Keep_Off return Boolean;
   --  **A hovel placed turned is walked where it is drawn** (John,
   --  2026-11-20, of the storehouse's way offered for it: "Let's do that").
   --  Once its walls and roof are up the feet go by it as it is drawn
   --  (Castle.Nav.Set_Drawn; House_View.Walked_Drawn): its walls as drawn
   --  are walls, its doorway as drawn the way in, and the square its blocks
   --  stand on is walked as the turf it looks like.  So its bed is in it as
   --  drawn, whoever is in it is where they are seen (nobody in it is drawn
   --  through its turn any more: only its builder, while its frame, walls
   --  and roof go up), and nothing is kept off it: it needs no keeping off.
   --  Fixed when a hovel is placed, with its ground made where it is drawn
   --  (House.Walk), and saved with it.  Set_Hovel_Walk (False),
   --  --no-hovel-walk: as it was before (walked as it stands, its people
   --  drawn through its turn, the ground it is drawn on kept off).  Saved.
   procedure Set_Hovel_Walk (On : Boolean);
   function Hovel_Walk return Boolean;
   --  **A building at 45 degrees is built where it is drawn** (John, 2026-12-06, of the call put to him the
   --  day before, whether the colony itself should walk a builder to where the work is drawn: "build it").
   --  Its blocks stand square to the grid and are drawn an eighth of a turn round; until now whoever built
   --  it, and whoever carried to it, went by the blocks as they stand and was drawn through the turn: some
   --  0.8 m aside for every metre from the point turned about, put on as they came, so that they were seen
   --  to slide and to hurry.  With this on (the default) **nobody is drawn through a turn any more while
   --  such a building is built: the band goes to where the work is seen**.  Of a storehouse on a stockyard
   --  along its path, of a hovel that is walked where it is drawn, and of the stable's building beside a
   --  path at 45 degrees:
   --    * the feet go by it as it is drawn from when its ground is made (a house's Pad_Done; the stable's
   --      first block laid), not only from when it stands: its walls as drawn are walls (a hovel's slow)
   --      from then, and where its blocks stand is level ground whatever stands there;
   --    * where its builder stands to lay a block, the block it reaches for (Work_Spot), where a ladder is
   --      stood and climbed, where a load for it is brought, where it is taken down from: each is the
   --      place as drawn (To_Drawn of the place as it stands);
   --    * a block is within reach, and somebody is in its way, by where it is drawn;
   --    * a ladder's foot is still kept as the building stands (Ladder_At: the game draws it through the
   --      turn, as everything of the building's own).
   --  What is laid on the ground where it is drawn already (its floor, a storehouse's yard, the stable's
   --  fence and trough) was always worked from there.  House_View.People_Turned is False of such a
   --  building throughout, and Shelter_View.Walked True from the stable's first block.
   --  Set_Build_Drawn (False), --no-build-drawn: as before.  Not saved: read as the band thinks.
   procedure Set_Build_Drawn (On : Boolean);
   function Build_Drawn return Boolean;
   --  **A turned hovel is placed wherever a square one would be** (John,
   --  2026-11-19: "we don't want to limit the player they need to be able to
   --  place diagonals on hillsides if they want to").  The fall of the ground
   --  (2 m at the most) is taken under its walls as they stand, as a square
   --  house's is, and its ground is made under it as drawn however far the
   --  land falls there.  Set_Turn_Fall (True), --turn-fall: the fall is
   --  taken under its walls as drawn too, as it was for some hours that day
   --  (on the hillside east of the reference stake no turned hovel was then
   --  placed).  Not saved: it is asked only when a lot is laid out.
   procedure Set_Turn_Fall (On : Boolean);
   function Turn_Fall return Boolean;
   --  **What one of the band finds there is no way to, the others are told**
   --  (2026-11-20; the rest of John's "Let workers go 250m for resources",
   --  for the gatherers and the porters).  A gatherer went for the bush
   --  nearest it, and where that stood across water it found no way,
   --  remembered so for a minute, tried the two after it, and said "can't
   --  get there": with a dozen such bushes nearer than the first it could
   --  reach, it went round them for ever (at an open site by a river: 722 of
   --  the gatherers' serf-hours in twenty days).  With this on (the default,
   --  and only while the band looks further: Set_Wood_Reach), the way to a
   --  bush, an apple tree or a place to fetch from is asked as a forester
   --  asks the way to a tree (Castle.Nav's pieces of ground first: no
   --  search for what they show out of reach); one with no way to it, found by somebody who has
   --  a way home, is nobody's to try for a day (ten where the search ran
   --  out: a long way round), so the next thought is of the next nearest,
   --  Ask_Tries of them at a time; and when none in reach is left untried
   --  the band looks a ring further, as it does when there are none.
   --  Set_Ways_Told (False), --no-ways-told: each finds out for itself, as
   --  before.  Saved, with what has been told.
   procedure Set_Ways_Told (On : Boolean);
   function Ways_Told return Boolean;
   function Ways_Told_Now return Natural;      --  how many places nobody is to try just now
   --  Whether the ground at (X, Y) lies under house K as it is drawn: within
   --  its walls' outer faces turned about its doorway, and Margin metres round
   --  them (one not turned: under its walls as they stand).
   function House_Drawn_On (K : Positive; X, Y : Float; Margin : Float := 0.0) return Boolean;
   function House_Walls_On (K : Positive; X, Y : Float) return Boolean;   --  (under its walls as they stand)
   --  The ground a turned house is drawn on off its own walls' place, for
   --  measuring (colony_run --turn-stats): the block columns under it as
   --  drawn and a block round (its eave) that are not under its walls as
   --  they stand (a fitted terrace checks the whole drawn footprint);
   --  those whose ground's top is not at its pad's level, and
   --  the most rows any is off; those with a tree, a bough or a bush over
   --  them as high as the house.
   type Drawn_Ground is record
      Columns, Off, Most_Off, Grown : Natural := 0;
   end record;
   function House_Drawn_Ground (K : Positive) return Drawn_Ground;
   --  For the checks and colony_run --turn-stats.  Yard_Ground, of a
   --  storehouse drawn turned (House_View.Yard_Turned): the block columns of
   --  all its ground as it is made (its yard, its staging, its way in), those
   --  not at the level they are to be at, and those with something growing
   --  over them.  House_Place, of any house drawn turned: where a spot is by
   --  it as it is drawn.
   function Yard_Ground (K : Positive) return Drawn_Ground;
   type Drawn_Place is (Off_It, In_Its_Wall, Within_It, Where_Its_Blocks_Stand);
   function House_Place (K : Positive; X, Y : Float) return Drawn_Place;

   --  **What of a stockyard is drawn as its design has it** rather than as
   --  its blocks are laid (Smooth_Covers, Fence_Pieces): a turned one's
   --  fence's rails, straight from post to post, two to a stretch, once the
   --  post that ends it stands; the planks over its gateways, straight from
   --  the gateway's post to the storehouse's corner as it is drawn, once
   --  laid; and its coverings' roofs, each as far back from its front as it
   --  is smoothed (Smoothed of Rows, Castle.Buildings.Cover_D_B), in the
   --  plane through its front and its back edge.  The game draws them.
   Max_Yard_Rails : constant := 96;
   type Yard_Rail is record
      A, B  : Vec3;                 --  the middle of the rail at either end, metres
      Plank : Boolean := False;     --  a plank over a gateway
   end record;
   type Yard_Rail_List is array (1 .. Max_Yard_Rails) of Yard_Rail;
   type Yard_Roof is record
      Front_L, Front_R, Back_R, Back_L : Vec3;    --  its top's corners, metres: its front (the higher
                                                  --  edge, toward the storehouse) from left to right
      Smoothed, Rows : Natural := 0;              --  rows of it smoothed, from its front, of so many
   end record;
   type Yard_Roof_List is array (1 .. 8) of Yard_Roof;    --  (Castle.Buildings.Max_Covers)
   type Yard_Pieces_View is record
      Rails : Yard_Rail_List;
      N_Rails : Natural := 0;
      Roofs : Yard_Roof_List;
      N_Roofs : Natural := 0;
   end record;
   function Yard_Pieces (K : Positive) return Yard_Pieces_View;
   --  The rails of the fence of a stable beside a path at 45 degrees (Set_Stable_Turn), each straight from
   --  post to post, two to a stretch, once both its posts stand (their blocks are pieces: the land does not
   --  draw them); its posts are a block column each.  None for any other stable.  The game draws them.
   function Pen_Rails (Of_Z : Natural := 0) return Yard_Pieces_View;   --  (Of_Z: of that stable; 0: Build_Stable's)
   --  A house's doorways, for the drawing of their leaves (John, 2026-11-17:
   --  "Add doors and animations to buildings"): one in a hovel's front, one
   --  in each end of a storehouse.  A doorway is still an opening of the
   --  walls that anyone walks through: nothing here is saved or simulated.
   type Doorway_View is record
      Foot   : Vec3 := (0.0, 0.0, 0.0);      --  on the floor in the middle of the wall's thickness, at one side of it
      Along  : Vec3 := (1.0, 0.0, 0.0);      --  level unit vector from there to its other side,
      Inward : Vec3 := (0.0, 1.0, 0.0);      --  and into the house
      Width  : Float := 1.0;                 --  metres
      Height : Float := 2.0;
      Hung   : Boolean := True;              --  (a gateway: its post is raised, so a leaf can hang there)
   end record;
   function Doorway_Count (K : Positive) return Natural;                 --  of house K
   function Doorway_At (K : Positive; N : Positive) return Doorway_View;  --  N in 1 .. Doorway_Count (K)
   --  Its windows the same way (the foot at the opening's lower corner, at
   --  its sill's top), for the trim drawn round them (John, 2026-11-19:
   --  "Thin trim around the tops and side(s)"); and a storehouse's two
   --  gateways, for their leaves ("yeah add the leafs on the gateways"): the
   --  foot on the ground as it lies at the storehouse's end of the gateway,
   --  Inward into the yard, Hung once the gateway's outer post is raised.
   function Window_Count (K : Positive) return Natural;
   function Window_At (K : Positive; N : Positive) return Doorway_View;
   function Gateway_Count (K : Positive) return Natural;                 --  2 for a storehouse on its yard, else 0
   function Gateway_At (K : Positive; N : Positive) return Doorway_View;
   function House_On (X, Y : Float) return Natural;
   --  The house whose walls stand, or are to stand, round (X, Y) (0: none).
   --  Beds (John, 2026-11-12: "when the campground is built have them pull
   --  or collect straw for a bed ... When they get assigned a home they can
   --  build a new straw bed in their house, we will let the old one decay
   --  outside when we add decay later").  Each of the band makes itself a
   --  bed of straw where it sleeps: by the fire once the camp is built, and
   --  another in its house when one falls to it; the one by the fire stays
   --  where it was made.  First values, his to tune:
   Bed_Straw : constant := 2;            --  sheaves of straw to a bed (or as many as it could come by: one at least)
   --  Its straw is the stockpile's, before the hovels being built have any
   --  of it (John, 2026-11-12: "serfs didn't create a bed when straw was in
   --  the stockpile, might have been reserved by the housing, basic needs
   --  take priority"); with none stored it cuts its own, as a porter cuts
   --  straw.  And its bed comes before the band's building (the paths; not
   --  the camp, which it waits for).  A bed changes nothing but where its
   --  maker is seen to lie.
   --
   --  Where each lies by the fire (John, 2026-11-12: "it would be nice if
   --  the serfs found level ground and slept perpendicular to the fire"):
   --  once the camp stands each of the band looks for a place of its own
   --  round the fire, lying across the way to it, on ground that is the
   --  camp's or nobody's, level under all its length, that it can get to
   --  and nobody else has; the nearest such to the fire.  Chosen once and
   --  kept (it makes its bed there), until something is built or dug where
   --  it lies.  First values, his to tune:
   Fire_Warm_M  : constant := 6.0;      --  within reach of a lit hearth or its embers
   Bed_Near_M   : constant := 3.0;      --  a sleeper's middle is no nearer the fire than this (clear of the camp's floor),
   Bed_Far_M    : constant := 5.5;      --  and no further (asleep within 6 m of a warm fire it is not cold)
   Bed_Ring_M   : constant := 0.5;      --  places are tried on rings this far apart, this far apart round each
   Bed_Apart_M  : constant := 0.9;      --  two sleepers lie this far apart at the least, middle line to middle line
   Bed_Step_M   : constant := 3.0;      --  a place a block out of level is as good as a level one this much further off,
   Bed_Uneven_B : constant := 2;        --  and one more blocks out of level than this is no place at all
   --  (with no such place within Bed_Far_M it lies as the band did before:
   --  on a ring round the fire, its feet to it, whatever the ground)
   procedure Set_Beds (On : Boolean);    --  off: the band as it was before it made beds (the older reference runs)
   function Beds return Boolean;
   function Has_Bed (I : Positive) return Boolean;   --  it has a bed where it sleeps now (its house's, if it has a house)
   function Straw_In_Beds return Natural;            --  sheaves, in all the beds made
   type Bed_View is record
      Made   : Boolean := False;
      Feet   : Vec3 := (0.0, 0.0, 0.0);  --  where its sleeper's feet are: it lies back from there,
      Toward : Vec3 := (0.0, 0.0, 0.0);  --  away from this (a point a metre beyond its feet)
      Tuck_M : Float := 0.0;             --  slide from the standing mark towards the wall when lying down
      By_Fire : Boolean := False;        --  at the camp, across the way to the fire: its sleeper turns to face it
   end record;
   function Sleeping_Place (I : Positive) return Bed_View;
   --  Where member I lies down to sleep now (Made: on a bed), and what its
   --  feet point to: its cloak lies there while it is not wearing it.
   function Camp_Bed_Straw (I : Positive) return Natural;

   --  A resident or stockhand setting down real straw. The load stays
   --  in the worker's hands until Make_Bed accepts it. The recipient
   --  can change while a carrier is on the way to the sleeping row.
   type Pallet_View is record
      Resident, House, Sheaves : Natural := 0;
      Place : Bed_View;
      Progress : Float := 0.0;
   end record;
   function Pallet_Work (I : Positive) return Pallet_View;

   --  Seven fly tents on the fifteen metre square. The open eighth
   --  sector leads from the cook to the wood stack. Across runs
   --  between the sleepers, Outward along the ridge away from the fire.
   subtype Pitch_Number is Positive range 1 .. 7;
   Tent_Depth : constant := Castle.Canvas.Depth;
   Tent_Spacing : constant := Castle.Canvas.Spacing;
   type Camp_Pack_Phase is (On_Rack, Collect_Pack, Lift_Pack, Carry_Pack, Set_Pack, Dropped_Pack, In_Camp);
   type Camp_Pack_View is record
      Phase : Camp_Pack_Phase := On_Rack;
      Kind  : Castle.Caravan.Camp_Load := Castle.Caravan.Fly;
      Row   : Pitch_Number := 1;
      Hand  : Natural := 0;
      Items : Positive := 1;
      Place : Vec3 := (0.0, 0.0, 0.0);
      Turn, Progress : Float := 0.0;
      From_Rack : Boolean := False;
   end record;
   function Baggage_Left return Castle.Caravan.Stacks;
   function Camp_Pack (Kind : Castle.Caravan.Camp_Load; Row : Pitch_Number) return Camp_Pack_View;
   function Hand_Pack (I : Positive) return Camp_Pack_View;
   function Pitch_By_Hand return Boolean;

   type Tent_Transfer is (Keep_Pitch, Strike_Pitch, Carry_Pitch);
   type Tent_Pallets is array (1 .. 4) of Natural;
   type Tent_View is record
      Centre, Across, Outward : Vec3 := (0.0, 0.0, 0.0);
      Places : Positive range 3 .. 4 := 4;
      Outside : Boolean := False;
      Pitched : Boolean := False;
      --  A hand at the tent can lower it or open it again. The last
      --  binding leaves the complete kit in reserve at Folded = 1.
      Folded : Float := 0.0;
      Hand : Natural := 0;
      Transfer : Tent_Transfer := Keep_Pitch;
      In_Use : Boolean := False;  --  a resident asleep here or on the way to bed
      --  Bedded counts actual pallets. Occupied counts residents
      --  needing their place here, even before the straw arrives.
      Bedded, Occupied : Natural := 0;
      --  Indexed by position across the tent, even after an exchange.
      Pallets : Tent_Pallets := [others => 0];
      Rolled : Castle.Canvas.Bed_Rolls := [others => False];
   end record;
   type Tent_List is array (Pitch_Number) of Tent_View;
   function Camp_Tents return Tent_List;
   procedure Set_Canvas (On : Boolean);

   function Camp_Bed (I : Positive) return Bed_View;
   --  The bed member I made itself at the camp (it lies there still when the
   --  member has a house, and when it is dead).

   procedure Build_Homes_Now (Last_First : Boolean := False; As_Laid : Boolean := False);
   --  A house for everyone without one, begun and built on the spot, nothing
   --  taken from anywhere, for as many as the housing zones have room for:
   --  for scripted starts (--homes-built) and the checks, as Supply is.
   --  (Last_First: the houses already begun are raised the last of them
   --  first, so that a house's ground is made ready before that of the
   --  earlier house beside it: for the checks.  As_Laid: a storehouse's yard
   --  is laid on the ground as it lies, as its builder lays it, where it is
   --  otherwise written as drawn up, at the floor's row everywhere: for
   --  whatever looks at a stockyard's ground, its stair or its walls.)
   procedure Tell_Walking_Map;
   --  What a step tells the walking map before anybody moves, told now: the
   --  turned hovels that stand, kept off; the buildings walked where they
   --  are drawn; the stepped walls nobody stands on (Set_Wall_Shut).  For a
   --  runner or a check that looks at the map straight after building on the
   --  spot, with no step between: until it is told, the map reads a
   --  storehouse drawn turned where its blocks stand.

   ------------------------------------------------------- a person, as data

   --  What there is to know of member I, for whatever shows it (a panel, a
   --  tooltip, later a report): its name is Name_Of, what it says it is
   --  doing Status, its looks Genome_Of.
   type Person_View is record
      Job      : Job_Kind := Unassigned;
      Director : Actor := No_One;
      Doing    : Act := Standing;
      Child, Elder : Boolean := False;
      Fed      : Float := 1.0;              --  0 (starving) .. 1 (full)
      Mood     : Float := 0.0;              --  0 .. 1
      Hungry, Starving, Asleep, Fending, Cold, Dead : Boolean := False;
      Carrying : Item_Kind := Nothing;
      Carried  : Natural := 0;
      Grain    : Natural := 0;              --  handfuls with its straw
      Zone     : Natural := 0;              --  the zone it stands in (0: none)
      Level    : Shares := [others => 0.0]; --  its skills, 0 .. 1
      Aptitude : Shares := [others => 1.0]; --  how fast it learns each
      Work     : Work_Kind := Handling;     --  what it is at now, for its practice
      Resting  : Boolean := False;          --  at rest: nothing its job brings in is asked for
      Trade    : Trade_Kind := No_Trade;    --  the trade it is at (a builder: a forester with a house to build)
      Site     : Natural := 0;              --  the house it is building (0: none)
      Home     : Natural := 0;              --  its house (0: none begun),
      Housed   : Boolean := False;          --  and whether it stands
      Has_Bed  : Boolean := False;          --  it has a bed of straw where it sleeps now
   end record;
   function Person (I : Positive) return Person_View;

   ------------------------------------------------------- demand

   --  Demand starts with the people and runs up the supply chain.  What
   --  is used is asked of the stores (the stockpiles, all of them together);
   --  the player asks for a surplus on top; and what the stores are then
   --  short of is what the band's producers work to bring in.  Nothing else
   --  sets them to work: with what is asked for in store, they stop.
   --
   --  The table has a row for everything asked: who asks, for what, and how
   --  much.  Who asks today:
   --    the people   food: what the band eats in a day (in points; any food
   --                 will do, counted as the pot would make it)
   --    a zone       the camp: logs for its fire, by the day (what it burns
   --                 from an hour before bedtime to waking, and one for the
   --                 cooking; in winter all day), and for its seats, once
   --    the paths    stone, for paving (Stone_Quota, till there are masons
   --                 to ask for it)
   --    an order     a surplus the player wants kept: of wood, straw, meat
   --                 or vegetables (Set_Reserve), and of food, in days (the
   --                 winter store: asked for all year; in winter it is eaten,
   --                 and whoever can still bring food in goes on doing so)
   --  Only an order is set by hand; the rest follow from what is there.
   --
   --  The stores stand at two levels for each good.  One with users is
   --  asked for once the stores are down to its surplus and Ask_Below_Days
   --  of its use, and until they hold the surplus and Ask_Until_Days of it.
   --  One nobody uses by the day is asked for while it is short of what is
   --  wanted (its surplus, and what is wanted once).  Whether each is being
   --  asked for is saved.  Stock is taken once a colony second.
   --
   --  Producers answer what is asked: a forester fells while wood is asked
   --  for, a porter fetches straw and stone while they are, a hunter hunts
   --  while meat is, or food; a gatherer gathers while food is asked for,
   --  or else whichever of its own kinds (Gathered) is, and that alone.
   --  Needs come first as ever: eating, sleeping, fending for oneself and a
   --  cook's gathering when it has nothing to cook ask nobody's leave.
   Ask_Below_Days : constant := 1.0;
   Ask_Until_Days : constant := 2.0;
   Gathered : constant Kind_List := [Vegetables, Berries, Apples];   --  what gatherers bring in

   type Asker is (The_People, A_Zone, The_Paths, An_Order, The_Workshop, The_Storehouse);
   type Ask_Kind is (By_The_Day, Once, Surplus);
   type Demand_Row is record
      Who    : Asker := An_Order;
      Zone   : Natural := 0;           --  A_Zone: which
      By     : Actor := No_One;        --  An_Order: whose (the player's)
      Kind   : Ask_Kind := Surplus;
      Food   : Boolean := False;       --  food of any kind, Amount in points; else What, by its own count
      What   : Item_Kind := Nothing;
      Amount : Natural := 0;           --  By_The_Day: what a day takes
   end record;
   --  Allow a separate zone for each building (stone, wood, straw),
   --  plus the camp, carpentry and a use and a reserve for each good.
   Max_Demand_Rows : constant := 3 * Max_Houses + 2 * Per_Kind'Length + 12;  --  includes two stable yards
   type Demand_List is array (Positive range <>) of Demand_Row;
   function Current_Demands return Demand_List;
   function Demand_Rows return Natural;
   function Demand_Row_At (K : Positive) return Demand_Row;   --  K in 1 .. Demand_Rows

   --  A good, as the stores stand to it.
   type Good_View is record
      Have    : Natural := 0;       --  stored, carried and on its way (food: points in store and in the pot)
      A_Day   : Natural := 0;       --  what its users take in a day
      Once    : Natural := 0;       --  what is wanted for a use, all told
      Surplus : Natural := 0;       --  what the orders ask kept on top
      Low     : Natural := 0;       --  asked for once the stores are down to this
      High    : Natural := 0;       --  and until they hold this
      Asked   : Boolean := False;   --  it is being asked for now
      Makers  : Natural := 0;       --  the living whose job brings it in
   end record;
   function Demand_For (K : Item_Kind) return Good_View;
   --  The job at the head of the queue, including a bill the shop
   --  cannot start. Short is the extra free stock needed to release it.
   type Timber_Hold is (No_Hold, Short_Stock, Fill_Rack, Blocked_Trestle, Missing_Carpenter, Fitting_First);
   type Timber_Request is record
      House : Natural := 0;
      Order : Castle.Equipment.Project := Castle.Equipment.No_Project;
      Queued : Castle.Equipment.Project := Castle.Equipment.No_Project;
      Ahead : Fitting := Ground;
      Hold  : Timber_Hold := No_Hold;
      Due, Short, Free, Fire, Building : Natural := 0;
   end record;
   function Workshop_Request return Timber_Request;

   --  Work and stock at a forest. A tree within reach of two yards
   --  may be visible from both. Incoming logs have just one destination.
   type Forest_View is record
      Zone, Cutting, Incoming, Stock, Outgoing : Natural := 0;
      Open : Boolean := False;
   end record;
   function Forest_At (Z : Positive) return Forest_View;
   function Timber_Source return Forest_View;
   function Room_For_Logging return Boolean;
   function Food_Demand return Good_View;   --  food as one good, in points
   function Food_A_Day return Natural;      --  points the band eats in a day (0 with needs off)

   function Asked_For (K : Item_Kind) return Boolean;
   --  K is to be brought in now: it is asked for by its own count or, a
   --  food that is hunted or gathered, food is.  This is the one question
   --  every producer puts before it sets out.

   procedure Set_Demand_Chain (On : Boolean);
   --  On (the default): as above.  Off: the colony as it was before there
   --  was a chain, for checks of the work alone and as a baseline: gatherers
   --  never stop, hunters hunt only while meat is short of its reserve, a
   --  wood reserve of none is no limit, and nothing has two levels.  Either
   --  way it sets the wood reserve to what that way of working starts with
   --  (the default surplus on, none off), so it is said before any order for
   --  wood.  Saved with the colony.
   function Demand_Chain return Boolean;

   ------------------------------------------------------- saves

   type Bytes is array (Natural range <>) of Interfaces.Unsigned_8;
   function Save return Bytes;
   procedure Load (B : Bytes; Ok : out Boolean);
   procedure Reset;   --  no colony at all

   ------------------------------------------------------- hunting

   --  A hunter goes for the nearest grown deer of a herd larger than
   --  Spare_Last (so a herd can always breed), while the colony is short
   --  of meat and deer are not spared.  It walks until it is Close_M off,
   --  then stalks (slowly, unseen until it is Castle.Herds.Stalked_M
   --  away) to Shoot_M, and with a clear line draws its short bow (Draw_S)
   --  and looses: a hit is likelier the nearer it is.  Hit or missed, the
   --  herd bolts.  A deer brought down lies where it fell; the hunter
   --  carries it home across its shoulders and butchers it at the
   --  stockpile, its meat and hide going into cells there.
   Spare_Last : constant := 3;
   Close_M    : constant := 30.0;
   Shoot_M    : constant := 18.0;
   Draw_S     : constant := 1.5;
   Butcher_S  : constant := 10.0;
   function Meat_Of (C : Castle.Deer.Class) return Positive;
   --  The meat a deer gives: pounds of it dressed, all of it kept if it is
   --  salted as it is butchered (below); with curing off, joints, as it was.

   --  The lord's cart, salt, and meat by the pound (John, 2026-11-12: "we
   --  need to up the amount of meat a single deer can provide, we are
   --  looking at 60lbs of field dressed meat from a deer that should be
   --  enough to feed a camp for a couple of days when smoked or cured ...
   --  the player is a minor noble tasked wtih improving the land by their
   --  lord, taxes on production would come after a few years, so the lord
   --  provides a small workforce a minimum of starting supplies so for now
   --  lets just add a cart with salt in it for curing, we can expand the
   --  supplies later and work the story in as we get to the players role,
   --  but for now that way a single deer can provide for the camp for a
   --  couple of days").  First values and first rules of mine, his to tune:
   --
   --  Meat is counted in pounds.  A doe gives 60 lb dressed (Deer_Lb: a
   --  stag more, a young stag and a fawn less), and a pound is worth
   --  Pound_Stew points in the pot, so that a doe's meat is two days' food
   --  for a band of six (60 x 48 = 2,880 points; six eat 1,440 a day).
   --
   --  The band arrives with a cart, the lord's, which stands a few metres
   --  from the homestake from the moment that is raised (Cart_Near_M to
   --  Cart_Far_M off, on the first level, open ground found going out a
   --  metre at a time and round from the north), with Cart_Salt_Lb of salt
   --  in it.  It is a thing in
   --  the world: nothing is zoned over it, a camp marked over it and a path
   --  laid through it are refused, nobody walks through it, and it can be
   --  pointed at (its sheet says what is left in it).
   --
   --  The band pulls it into the stockpile zone nearest it (John,
   --  2026-11-13: "the cart, can they pull it into the closest stockpile
   --  zone?"), as an extra task of the band's (after the camp and its seats,
   --  before the paths), once there is one: one of them goes to its shafts,
   --  lifts them and pulls it at Cart_Tow_Pace of a walk to a place in the
   --  zone held for it from the start, where it is set down.  The place is
   --  two of the zone's places side by side, empty, the nearest such to it
   --  in the zone nearest it that has them, on level ground (its bed square
   --  to the grid, along the way the two lie); nothing is put on a place
   --  under it, standing or held for it, and nothing else about the
   --  stockpile changes.  In tow it is nothing of the world: drawn behind its
   --  puller, its middle Cart_Shaft_M back.  Its puller called away (to
   --  other work, dead): it is set down where it is, or near, or back where
   --  it stood.  Standing in a stockpile zone it stays.  Its salt is
   --  fetched and used as before.  Set_Cart_Pull (False), --no-cart-pull:
   --  it stays where it stood, as before.  **Off by default since
   --  2026-11-25** (John, answering the arrival's calls with the stable: "the
   --  carts can be drawn and stored there as well.  So we can remove the
   --  pull the cart to the stockpile"): the lord's cart stays where it is set
   --  down at the founding until the stable takes it (The stable) or the
   --  stockman brings it before the storehouse; --cart-pull: pulled into a
   --  stockpile, as from 2026-11-13 (the eighth reference run, and the
   --  sites' stockpile put down over the standing cart, say it).
   --
   --  A hunter with empty hands keeps salt by for its kills: while the
   --  stockpiles hold less than Salt_Keep_Lb of it, the cart has some and
   --  there is room to store it, it fetches a sackful (Carry_Limit (Salt))
   --  from the cart to a stockpile before it goes after deer.
   --
   --  A deer is salted as it is butchered, with the salt in the stockpiles:
   --  a pound of salt to Lb_Per_Salt of meat.  Salted, all of its meat is
   --  kept.  With no salt, only what can be eaten before the rest turns is
   --  kept: one pound in Fresh_Div (with some salt, that much of it is
   --  salted and the rest goes as unsalted meat does). When short of winter
   --  food and completely out of salt, a working kitchen can also use up
   --  to half a mixed pot from the carcass if the rail has space after all
   --  other claims. Kept_Of gives the ordinary yield. Nothing spoils once
   --  it is stored: spoilage is a later stage's, and until then this is the
   --  whole of what salt does.  Meat is never asked for in salt's name, and
   --  salt is never in the demand table: nobody of the band can make it.
   --
   --  Set_Curing (False), --no-curing: the band as it was before any of
   --  this: no cart, no salt, meat in joints (a doe 8, a joint 30 points in
   --  the pot, four to a load, twenty to a place).  The seven older
   --  reference runs are held at it.
   type Deer_Yield is array (Castle.Deer.Class) of Positive;
   Deer_Lb      : constant Deer_Yield :=
     [Castle.Deer.Fawn => 20, Castle.Deer.Doe => 60, Castle.Deer.Young_Stag => 45, Castle.Deer.Stag => 75];
   Deer_Joints  : constant Deer_Yield :=
     [Castle.Deer.Fawn => 3, Castle.Deer.Doe => 8, Castle.Deer.Young_Stag => 6, Castle.Deer.Stag => 10];
   Pound_Stew   : constant := 48;      --  points a pound of meat gives in the pot
   Meat_Load_Lb : constant := 20;      --  pounds of meat carried at once
   Meat_Cell_Lb : constant := 120;     --  and to a stockpile's place (two does)
   Lb_Per_Salt  : constant := 10;      --  pounds of meat a pound of salt cures
   Fresh_Div    : constant := 4;       --  ordinary share before any kitchen portion
   Rail_Lb      : constant := 30;      --  fresh cuts of two unsalted does per receiving site
   function Hanging_Room return Natural;
   Cart_Salt_Lb : constant := 40 * 6;  --  forty measures of six pounds (one doe each)
   Salt_Keep_Lb : constant := 16;      --  a hunter fetches more when the stockpiles hold less (two stags' worth)
   Cart_Near_M  : constant := 4.0;     --  the cart stands this far from the stake at the least,
   Cart_Far_M   : constant := 20.0;    --  and no further (found none so near: there is no cart)
   Cart_Long_B  : constant := 8;       --  its bed, in block columns: 2 m long
   Cart_Wide_B  : constant := 4;       --  and 1 m across
   Cart_Up_B    : constant := 3;       --  and this many rows over the ground it stands on (its floor's top: 0.75 m)
   Cart_Tow_Pace : constant := 0.6;    --  pulling it, a walk's pace this much of its own
   Cart_Shaft_M : constant := 2.3;     --  from its middle to the bar across its shafts (where its puller stands)
   Max_Carts    : constant := 3;       --  stores, kit and household baggage

   procedure Set_Curing (On : Boolean);
   --  Said before the stake is raised (the cart comes with the band); off:
   --  the band as it was.  Saved with the colony.
   function Curing return Boolean;
   function Kept_Of (Lb, Salt_Lb : Natural) return Natural;
   --  What is kept of Lb pounds of a deer butchered with Salt_Lb pounds of
   --  salt to hand.
   function Salt_For (Lb : Natural) return Natural;   --  the salt that all of it takes

   type Cart_View is record
      Here  : Boolean := False;            --  there is one
      At_P  : Vec3 := (0.0, 0.0, 0.0);     --  the middle of it, on the ground it stands on
      Along_X : Boolean := True;           --  it lies along the world's X (else along Y)
      Slant : Integer range -1 .. 1 := 0;  --  standing with its bed aslant: along (1, 1), or (-1) along (1, -1); 0:
                                           --  square to the grid, Along_X saying which way (blob 55)
      Salt  : Natural := 0;                --  pounds of salt left in it
      Stores : Provision_Counts := [others => 0];
      Turn  : Float := 0.0;                --  the way its shafts point (radians)
      Towed : Boolean := False;            --  in tow, by
      By    : Natural := 0;                --  that member
      Horse : Natural := 0;                --  in tow, its horse in its shafts (Horse (K)), led by By
      Kit   : Boolean := False;            --  the second cart, the kit cart (the arrival, below)
      Loads : Natural := 0;                --  loads of a serf's on it, a stockhand's from a stockpile (blob 59)
      Down  : Boolean := False;            --  turned about by hand (Set_Hand_Turns): let down where it stands, its
                                           --  horse out of its shafts, in the middle of a trip (not in tow)
      Swung : Boolean := False;            --  and swung round by its shafts, its leader at their end (in tow, By)
   end record;
   procedure Set_Clear_Carts (On : Boolean);
   --  Find a place for parked carts outside new works. This changes
   --  future orders only. Existing reservations travel with the carts.
   procedure Set_Cart_Pull (On : Boolean);
   function Cart_Pull return Boolean;
   --  **A cart's bed may lie aslant** (2026-11-27, for the stable beside a path at 45 degrees; blob 52): a
   --  cart set down in the yard of such a stable stands along that yard.  Its bed is then the block columns
   --  whose middles lie in the 2 m by 1 m turned an eighth of a turn about its middle (28 of them, its
   --  middle on a corner of blocks), laid as logs of the state Castle.Blocks.Piece (the land does not draw
   --  them: the cart's boards are drawn turned with the cart).  Whether a bed is aslant is said when it is
   --  set down and kept with the cart (Cart_View.Slant, saved), never worked out from the way its shafts
   --  point: the lord's cart before a storehouse drawn turned is a turned cart over a square bed, and a bed
   --  is lifted after its cart has been swung round.  Lifted, a cart is square again until it is set down.
   --  (For the checks: cart K, standing, lifted and laid again where it stands with its bed so; and whether
   --  a block column is under a standing cart's bed, to the column.)
   procedure Lay_Cart_Aslant (K : Positive; Slant : Integer);
   function Cart_Bed_On (Bx, By : Integer) return Boolean;
   function Cart_In_Stockpile return Boolean;   --  it stands, its middle on a stockpile zone's ground

   --  **The arrival** (John, 2026-11-25: "we are going to add horses, horses
   --  pulling carts, and serfs leading horses pulling carts.  The game starts
   --  with two horses and two carts, see the new refrence.  When the player
   --  places the homestake/sqare the serfs will now phase in some distance
   --  away and walk towards the camp before setting up, with the horses and
   --  carts"; the reference is his design document's start: two carts and two
   --  horses from the Count).  First values and rules of mine, his to tune:
   --
   --  At the first step with a stake raised (its ground is in by then) the
   --  band is put on a way in to it, Arrival_M off.  Of sixteen bearings
   --  round the stake, the ground Arrival_M off on each, the way from there
   --  to the stake that takes the least time is taken (within the colony's
   --  own ground; a way a cart can take all the way first, then the way a
   --  cart can take furthest: Cart_Way).  The band stands strung along that
   --  way's first metres, the two carts behind, each drawn by its horse with
   --  a member of the band at the horse's head (Leading), and the rest of the
   --  band ahead of them (Arriving); all walk at Arrival_Pace, each to where
   --  it would have stood at the founding round the stake, and there begins
   --  as the band always has.  Until the band is put there it is nowhere
   --  (Placed is False: the game draws none of it, and nothing of it is
   --  pointed at).
   --
   --  The carts come in along the line each is to stand on: the lord's cart
   --  where it has always stood from the founding (Place_Cart's place, its
   --  long side to the stake), the kit cart beside it, Kit_Apart_M further
   --  out; the leader walks its horse straight in from behind that place to
   --  where the cart stands there, the cart is set down (its bed laid, as the
   --  lord's cart's is), the horse is led on out of its shafts and left
   --  standing (it needs nothing and does no work: drawn only; call 4 of
   --  2026-11-22, by default), and its leader walks to its place.  A cart
   --  goes where its leader walks, its horse in its shafts Horse_Back_M
   --  behind the leader, its own middle Cart_Back_M behind (along the way the
   --  leader has walked).  **Where the way in stops being a way a cart can
   --  take** (a step up or down of more than a block, or no ground Cart_Room_M
   --  to either side) the cart is set down at the last place before that on
   --  its way where its bed fits, its horse led out and left beside it, and
   --  the band goes on on foot (call 3 of 2026-11-22, by default); and so if
   --  no place by the stake takes it (three hillside squares had no cart).
   --
   --  An order given while they walk is kept and taken up there (a job:
   --  Set_Job leaves them walking). First orders draw tools from the kit
   --  cart. Spare tools go on the rack and are counted separately from
   --  provisions. The cart keeps its visible load and stays where it is set
   --  down (the lord's cart is pulled into a stockpile, as before).
   --
   --  Set_Arrival (False), --no-arrival: the band round the stake the moment
   --  it is raised, the lord's cart beside it, no second cart and no horses,
   --  as before.  Said before the stake is raised; saved with the colony.
   Arrival_M      : constant := 64.0;   --  the way in starts this far from the stake (straight)
   Arrival_Pace   : constant := 1.0;    --  they walk in at this many metres a second on grass (a walk is 1.3)
   Horse_Back_M   : constant := 2.45;   --  a horse's middle this far behind its leader, along the way
   Cart_Back_M    : constant := 4.55;   --  and its cart's middle this far (in its shafts: a horse is 1.55 m long)
   Kit_Apart_M    : constant := 2.75;   --  the kit cart stands beside the lord's cart, its middle this far out
   Cart_Room_M    : constant := 0.75;   --  a way a cart can take has ground this far to either side
   Max_Horses     : constant := Max_Carts + 2;
   procedure Set_Caravan (On : Boolean);
   --  Replay a pre-delivery start. A saved game always keeps the
   --  actual rack and shipment it had at the time of saving.
   procedure Set_Rack_Delivery (On : Boolean);
   function Full_Caravan return Boolean;
   function Starting_Loads return Castle.Caravan.Manifest;
   function Mount_Of (I : Positive) return Natural;
   function Dismount (I : Positive) return Float;   --  progress from saddle to ground
   Baggage_Cart : constant := 3;
   function Long_Bed (K : Positive) return Boolean;
   function Opening_Packs (K : Positive) return Boolean;
   procedure Set_Arrival (On : Boolean);
   function Arrival return Boolean;
   procedure Set_Arrival_M (Metres : Float);
   --  (checks: the way in starts this far from the stake, Arrival_M unless said; the made-up world is
   --  64 m across.  Not saved: it matters at the founding alone)
   function Placed return Boolean;
   --  The band has been put where it is (False only from the stake's raising
   --  to the first step, with the arrival on: draw and point at none of it).
   function Cart_Count return Natural;                 --  carts that have actually arrived
   function Cart_Of (K : Positive) return Cart_View;   --  Cart_Of (1) is Cart
   type Horse_View is record
      Here   : Boolean := False;
      At_P   : Vec3 := (0.0, 0.0, 0.0);   --  the middle of it, on the ground
      Turn   : Float := 0.0;              --  the way it faces (radians)
      Coat   : Natural := 0;              --  Castle.Horses.Coat'Pos
      Cart   : Natural := 0;              --  the cart in whose shafts it is (0: none)
      Rider  : Natural := 0;
      Led_By : Natural := 0;              --  the member whose errand it is (0: none): at its head, or still
                                          --  on its way to it (a trip is on)
      In_Hand : Boolean := False;         --  that member has it by the halter (Horse_In_Hand)
      Tied_To : Natural := 0;              --  parked cart, once standing at its corner
      Knot : Vec3 := (0.0, 0.0, 0.0);     --  top of the corner post in world space
   end record;
   function Horse_Count return Natural;
   function Horse (K : Positive) return Horse_View;

   --  The two riding saddles belong to their original mounts. Their
   --  location follows dismount and stall assignment, including on load.
   type Saddle_Place is (No_Saddle, Under_Rider, With_Kit, On_Arm);
   type Saddle_View is record
      Place : Saddle_Place := No_Saddle;
      Site, Bay : Natural := 0;
      Wall, Outward : Vec3 := (0.0, 0.0, 0.0);
   end record;
   function Saddle_Of (K : Positive) return Saddle_View;
   function Leading_Horse (I : Positive) return Natural;
   --  the horse of member I's errand (0: none): from the moment the errand is its own, while it still walks
   --  to the horse (a trip is on: what the colony, the checks and the runner ask)
   function Horse_In_Hand (I : Positive) return Natural;
   --  the horse member I has by the halter (0: none): Leading_Horse once its leader has got to it and taken
   --  it (John, 2026-11-27: "the reins also attached to the serf the moment they decide to go get the horses
   --  so the reins stretch accross the map, that needs to be fixed").  What is drawn asks this: the lead, the
   --  leader's arm, the horse's head.  A view: nothing kept, nothing saved (a train's leg is).
   type Stand_Kind is (No_Cart, By_Stake, Near_Way_End, On_The_Way, Where_It_Started);
   --  How a cart's place was found at the arrival: by the stake, walked in to along its own line; near the
   --  lord's cart or the way's end by the tow's test; the last place on the way in its bed fits; or none
   --  nearer than where it started (it stands there)
   type Stand_Kinds is array (1 .. Max_Carts) of Stand_Kind;
   type Arrival_View is record
      Stood   : Stand_Kinds := [others => No_Cart];   --  (a measure, not saved)
      Tried   : Boolean := False;       --  the first step with a stake has come: the band has been put
      Bearing : Integer := -1;          --  the way in's, of sixteen (0 north, then clockwise); -1: none was
                                        --  found (the band where the stake was raised, as before)
      Long    : Float := 0.0;           --  its length (metres)
      Cart_M  : Float := 0.0;           --  of it a cart can take, from its start
      In_At   : Long_Float := -1.0;     --  the colony's hours when the last of the band was at its place
                                        --  (-1: not yet; a measure, not saved)
   end record;
   function Arrival_Of return Arrival_View;

   --  **The stable** (John, 2026-11-25, answering the arrival's calls on the
   --  kit cart and the horses: "we are going to add a small stables zone for
   --  the horses a small pen for grazing and feeding, the carts can be drawn
   --  and stored there as well.  So we can remove the pull the cart to the
   --  stockpile").  First values and rules of mine, his to tune:
   --
   --  A zone of its own kind (Stable_Zone), put down whole with its path as a
   --  stockpile is (Place_Box with Stable_Box): a box Stable_Side_M along its
   --  path and Stable_Deep_M back from it (Box_Deep_M), held by its middle and
   --  turned, drawn to a path the same ways.  **Its layout** (his second
   --  message: "Not just a pen an actual stables, that has pen access, and an
   --  area in front the stables to park the carts and enter the stables, a
   --  small place to stage hay/staw, and a trough to feed the horses"): from
   --  its path back, a yard Stable_Yard_M deep, open to the path, where the
   --  carts stand and the stable is entered; the stable's building
   --  (Castle.Buildings.Shelter_Design) in the middle of the yard's back, its
   --  door on the yard, a doorway at its back onto the pen; the pen, the rest
   --  of the box, behind the building and round its two ends, fenced, entered
   --  through the building alone.  (Stable_Part says which a point is in.)
   --  Refused aslant (Stable_Aslant: a path at 45 degrees takes no stable yet,
   --  his call), and where the building's ground is not the zone's or lies more
   --  than Stable_Even_B rows off its middle (Stable_Uneven).  Its ground
   --  is what the box's lot plans as a stockpile's is (no ledge higher than
   --  Zone_Step_M climbed; a tree or a boulder in it left standing, its ground
   --  out), with no places for things; what grows on it stays (it is grazed).
   --  Refused where a stockpile's box is, and where a stable is placed already
   --  (one, placed once), where a cart stands in its box (a cart's bed is no
   --  zone's ground, and a pen round it would shut it in), where its ground
   --  rises steeply (a stockpile's test, with Set_Steep_Refuse) and where less
   --  than Stable_Least of its box is ground it can take.  A horse standing on
   --  it walks off it (Keep_Horses), as off any zone.
   Stable_Side_M : constant := 10.0;
   Stable_Deep_M : constant := 12.5;
   Stable_Yard_M : constant := 4.5;
   Stable_Even_B : constant := 2;        --  the building's ground: no block column more than this off their middle
   Stable_Least  : constant := 0.75;     --  of its box's block columns, at the least, its ground
   function Stable return Natural;       --  the stable's zone (0: none): the one in use
   --  **A stable replaced** (stage 6c, the rest of his second step of 2026-11-28, read with his words on the
   --  stockyard: "they need to have built somewhere for stockyard goods and carts and stuff to go ... they
   --  can mark it for removal and they can move everything to the new location, then begin the
   --  deconstruction").  Once the stable stands a second may be put down, the replacement: the band builds
   --  it as it built the first (Build_Stable: the one its building looks to), and it stands empty.  The
   --  first ordered removed (Remove_Stockpile on its zone; the Remove tool's click) is refused with "the
   --  stable stays: there is nowhere to put its horses and carts (another stable, standing)" until the
   --  replacement stands.  Then at once the replacement is the stable in use: the horses are led into its
   --  pen and the carts drawn into its yard as they were into the first (Go_Stable_Horse, Go_Stable_Cart),
   --  the stockhands' rounds, the trips and the horses' straw are its; the straw that lay at the first goes
   --  back to the stores.  When no horse and no cart is on the first's ground a builder takes it down, its
   --  building, fence and trough (Go_Unpen, Unpen_Bout: the blocks of its list from the last, as a hovel is
   --  razed), half its wood and straw back to the stores; then its zone is gone (its level ground, its
   --  banks' walls and its path stay).  The order is not taken back.  A replacement not yet in use may
   --  itself be ordered removed: taken down as far as it is built.
   --  Set_Stable_Replace (False), --no-stable-replace: the stable is placed once and never removed, as
   --  before.  Nothing new saved (a stable ordered removed is its zone's Leaving).
   procedure Set_Stable_Replace (On : Boolean);
   function Stable_Replace return Boolean;
   function Stable_Wanted return Boolean;    --  a new stable or an extension can be ordered
   --  Check this yard only, or the newest eligible one when Site is
   --  zero. Return zero when no extension can be ordered there.
   --  Whether the larger footprint fits is still up to the placement survey.
   function Stable_Extension_Site (Site : Natural := 0) return Natural;
   function Spare_Stable return Natural;     --  a second site for overflow or replacement (0: none)
   function Leaving_Stable return Natural;   --  the zone of a stable ordered removed (0: none)
   function Build_Stable return Natural;     --  the yard being extended, otherwise the second yard when present
   function Other_Stable return Natural;     --  the other stable, where two stand: one in use beside a replacement being
                                             --  built, or one ordered removed beside the one in use (0: none): what the
                                             --  game draws of a stable it draws of both
   function Horses_On (Z : Natural) return Natural;   --  (the horses and the carts standing on stable Z's ground)
   function Carts_On (Z : Natural) return Natural;
   function Unpen_Bouts return Natural;      --  (measures, not saved: bouts of taking a stable down;
   function Stable_Emptied_H return Long_Float;   --  when no horse or cart was left on one ordered removed, and
   function Stable_Gone_H return Long_Float;      --  when its zone was gone, in the colony's hours, -1.0: not yet;
   function Stable_Left_Standing return Integer;  --  and, read from the world as its zone went: blocks of its list
   function Stable_Left_Over return Integer;      --  still standing, and blocks of timber, plank, thatch or daub
                                                  --  over its ground's own rows; -1: none gone in this run)
   function Box_Deep_M (Kind : Box_Kind) return Float;   --  how far back from its path a box reaches
   type Stable_Part is (Not_In_It, Yard, Building, Pen);
   function Stable_Part_At (X, Y : Float) return Stable_Part;   --  (where in the stable (X, Y) lies)
   --  **Its pen** (his "a small pen"; the low fences of his pictures, as
   --  `bird-s-eye-view-medieval-village.jpg` has round a yard): a fence round
   --  the pen a metre high, posts and two rails of timber as the stockyard's
   --  fence is, a post at each corner and every Pen_Post_M along each side, on
   --  the outermost block columns of the pen that are the zone's ground (the
   --  box's ends and back, and the yard's back edge to either side of the
   --  building), each column's on its own ground as it lies; no gateway: the
   --  building's doorways are the way in.  **The building** is laid with it, of
   --  the same blueprint as a hovel's (Castle.Buildings.Blueprint: its frame,
   --  walls, gables, thatch and the thatch's dressing), on its ground made level
   --  first, a block column at a time, at the middle of that ground (dug off
   --  or filled up with earth: what is dug off is trodden in, what is filled up
   --  is the site's own), thatched from the ground or a short trestle
   --  step on clear floor. Nothing of it is kept: it is
   --  read from the zone's frame and ground, and what of it stands from the
   --  blocks.  The band builds it as it builds the square's
   --  walls, an extra task (on Think's list of reasons): a log fetched from
   --  the stores by one who carries logs (the cook or a forester) and put
   --  down at the pen, and the fence laid from what lies there, a bout at a
   --  time (Pen_Bout_B blocks within reach, Tamp_S of work) by anyone at an
   --  extra task (a sheaf of straw for its daub and thatch, by anyone at one);
   --  a log makes Planks_Per_Log blocks of timber, a sheaf Thatch_Per_Sheaf of
   --  daub or thatch.  The stable stands (Zone_View.Built) once all of it is
   --  laid.
   --  Set_Pen_Fence (False), --no-pen-fence: nothing of it is built (no
   --  building, no fence, no trough); the stable stands as
   --  soon as it is placed.  Said when it is placed (kept by its Built).
   Pen_Gate_M : constant := 2.5;
   Pen_Post_M : constant := 2.0;
   Pen_Bout_B : constant := 16;
   procedure Set_Pen_Fence (On : Boolean);
   function Pen_Fence return Boolean;
   --  **The stalls** (his answer of 2026-11-25, evening: "increase the size of
   --  the stable, with two stalls 3x3 each, open to the pen, and an entry way
   --  3x3, so the stable is 9x3, entrace to the stable is 3 spaces from the
   --  path, and the stable runs along the edge of the zone"): a stable placed
   --  from then on is laid out with Castle.Buildings.Stalls_Design, its left
   --  side on the edge of its box where the box begins (its first metres along
   --  its path), its front Stalls_Yard_M back from the path's edge on a yard
   --  that deep, running back from there: the entry way (its door on the yard,
   --  a doorway onto the pen in its right side, the place for straw inside it),
   --  then two to five stalls, each open on its right side; the pen is the rest of
   --  the box behind the yard, fenced along the yard's back beside the building,
   --  its far end and its back; the trough in the pen against the building's
   --  right wall between its doorway and the first stall; the carts stand in
   --  the yard beside the pen, their shafts toward the entry way.  Said when
   --  the stable is placed and kept with it (saved, blob 49).
   --  Set_Stable_Stalls (False), --no-stable-stalls: the horse shelter in the
   --  middle of the back of a yard Stable_Yard_M deep, as above.
   Stalls_Yard_M : constant := 3.0;
   procedure Set_Stable_Stalls (On : Boolean);
   function Stable_Stalls return Boolean;
   --  On modular sites only the shed and cart access stay level.
   --  Stable_Row fits the paddock to the survey. The original rule below
   --  still applies to earlier sites and --no-pastures.
   --  **Built flat** (his answer of 2026-11-25, evening: "The zone get's built
   --  flat, but when they flatten the pen leave the grass"): a stable with its
   --  stalls placed from then on has the whole of its ground made level by the
   --  band before anything of it is built, block column by block column, at
   --  the level of the ground along its path's edge (the median of its yard's
   --  first half metre: so that a cart comes in from its path on the level),
   --  dug off or filled up with the site's own earth; where the pen's ground
   --  is cut or filled its top is grass again; the yard's is left bare.  It is
   --  refused where its ground rises and falls more than Stable_Fall_B (the
   --  stockyard's three metres) or something stands where its building is to
   --  be (a tree, a boulder), no longer where its building's ground is uneven.
   --  No wall is built where it is cut into the ground or raised over it.
   --  Said when the stable is placed and kept with it (saved, blob 50).
   --  Set_Stable_Flat (False), --no-stable-flat: its building's ground alone
   --  is made level, as before.
   Stable_Fall_B : constant := 12;
   procedure Set_Stable_Flat (On : Boolean);
   function Stable_Flat return Boolean;
   --  **Nobody shut in by its building** (John, 2026-11-27: "We need to fix
   --  the stables"; of the paths, 2026-11-17: "need make sure serfs have a way
   --  to continue their work if they meet obstacles").  Three ways a stable
   --  built flat held someone, and was itself held up:
   --  its **fill**: its levelling left a block column for as long as anyone
   --  stood in it, and never lifted or moved them (a house's ground has
   --  Stand_On_Fill): an idle serf standing in a hollow kept the stable from
   --  ever being built, a metre under its ground once all round was filled.
   --  Now a column someone is walking over is left for the next bout, and one
   --  someone stands still in is made level all the same, and whoever stands
   --  still in it then stands on its ground (Stand_On_Level: lifted, or let
   --  down where it was cut from under them; Stable_Stood counts them);
   --  its **walls**: one standing where a block was to go was stepped aside
   --  (Make_Way) to the nearest block column whose top was within a step of
   --  its feet, which beside a wall going up is the wall: a row up at a time,
   --  timber to timber, until it stood on the wall with no way down and the
   --  wall's next block was never laid.  Now it steps aside onto the stable's
   --  ground at its level alone (earth or its floor, with a way to the
   --  stake), down from whatever of it it stands on;
   --  its **strip**: between the stalls' back wall and the fence at the box's
   --  back lay a quarter metre of pen from which, both standing, no way led
   --  out where the land behind lies lower.  Now the fence turns in at the
   --  building's back corner, along its right wall's line to the box's back
   --  (Stable_Plan's Strip_Out: 94 block columns of fence for 105), and the
   --  half metre behind the building is outside the pen and left as the land
   --  lies, not made level (level, where the stable is cut into a slope, it is
   --  a trench between the wall and the bank): the land comes up to the
   --  building's back wall as it does to its side at the box's edge.
   --  Said when the stable is placed and kept with it (saved, blob 52), for a
   --  stable with its stalls built flat.  Set_Stable_Way_Out (False),
   --  --no-stable-way-out: all three as before.
   procedure Set_Stable_Way_Out (On : Boolean);
   function Stable_Way_Out return Boolean;
   function Stable_Stood return Natural;      --  (a measure: how often someone was stood on its ground by its levelling)
   --  **The whole of its box** (John, 2026-11-27: "We need to fix the stables.
   --  There is a gap in the fence"; his rule of 2026-11-25: "The zone get's
   --  built flat"): the fence is given to the zone's ground, and a block column
   --  of the box that was not its ground (a stump's in his game, a bush's)
   --  had no fence.  A stable with its stalls, built flat and to be built
   --  (Set_Pen_Fence), placed from then on takes every block column of its box
   --  as its ground whatever stands on it (Plan_Lot's Take_All: not a path's,
   --  another zone's, a kept strip's, a cart's, nor water: its placing is
   --  refused over those as before, or the column is left out and
   --  Stable_Ground counts it), and what stands on it is cleared before
   --  anything is built: a tree that stands is felled by the band at an extra
   --  task as a placed stockpile's is (Tree_In_Box, Go_Fell_Box), its stump
   --  taken out at the felling, whatever kind of tree it is (an apple tree
   --  too: his call); with Set_Box_Fell off no tree is felled and a standing
   --  tree's foot is left out of its ground, as before.  A felled tree's foot
   --  in a stable is never a stump to take out afterwards (Box_Stump): its
   --  fence and its frame are timber laid where the tree stood.  **Level means
   --  level and clear** (Column_Left, one answer for the count of what is
   --  left, the choice of the next column and the act): at the level a column
   --  is done only when no bush stands over it (cut, on the yard, the pen and
   --  where the building is to be) and its top is grass in the pen (a boulder's
   --  top or a stump's cut off at the level made grass) and no trunk's
   --  elsewhere (made earth); a column a tree stands on waits for the felling.
   --  It is no longer refused for a tree, a stump or a boulder where its
   --  building is to be.  A tree nobody finds a way to (from where there is a
   --  way home) is left for Tree_No_Way_S, as a forester's is, and the stable
   --  is built round it meanwhile.  Said when the stable is placed and kept
   --  with it (saved, blob 53).  Set_Stable_Whole (False), --no-stable-whole:
   --  its ground is what the box's lot plans, as before.
   procedure Set_Stable_Whole (On : Boolean);
   function Stable_Whole return Boolean;
   --  **Its yard beaten** (John, 2026-11-27: "we need to beat the ground
   --  outside the fence", and asked which ground: "you assumed right on the
   --  beat the ground at the stables, the area in front of the stable
   --  entrance"): the yard, the box's first metres from its path where the
   --  carts stand and the stable is entered, is bare earth all over once it
   --  stands: it had been bare only where it was dug or filled, its turf left
   --  where it lay at the level (in the played game 398 of its 480 block
   --  columns bare, a triangle of grass left).  With the levelling: a yard
   --  column at the level is done only when its top is bare earth (Dirt) and
   --  nothing grows on it (Column_Left); turf, what grows, ore or a boulder's
   --  top there is made earth.  Bare earth is what the dug yard already is;
   --  the path's own trodden earth is the other way (his call).  The pen
   --  keeps its grass.  Said when the stable is placed, for one that takes
   --  the whole of its box, and kept with it (saved, blob 54).
   --  Set_Stable_Beaten (False), --no-stable-beaten: its turf left, as before.
   procedure Set_Stable_Beaten (On : Boolean);
   function Stable_Beaten return Boolean;
   --  **The stable's banks** (John, 2026-12-06, the afternoon, of the zones' edges on uneven ground put to
   --  him as a call: "we already have the rules for how things are built on different level terrain, I
   --  don't understand what the problem is").  The rule there is (his of 2026-11-12 and 2026-11-21: a
   --  site's bank of more than Retain_Over_B is a wall of stone from the stockpile, a stone
   --  Wall_Per_Stone blocks of it) held at the square, the stockyard and every hovel; a stable's ground
   --  is made level whole, and where the land beside it lay more than a block higher or lower its bank
   --  stood as bare earth (colony_run --edge-stats, read from the ground: of 2,102 such sides at the
   --  gate's stables none was of stone).  With this on (the default) a stable that stands has its
   --  banks walled: a block column of its ground that stands more than Retain_Over_B over the lowest
   --  land squarely beside it is stone **from its top** down to that, and the land squarely beside it
   --  (nobody's ground, or a path's: never another zone's, nor a strip kept for the square's wall) that
   --  stands that much over its level is stone from its top down to its level: as a wall's top is stone
   --  at the square, the stockyard and a hovel.  A top stays what it is where it is a path's or a
   --  floor's own (trodden earth), where a bush or a boulder stands on it (or, on the land beside, a
   --  trunk), and on a path's own strip and the ground between a path and the stable (Set_Path_Verge:
   --  that is the path's to lay, at its own row).  No column's height is moved.  A top of stone is the
   --  stable's ground as the rest is: level and done (Column_Left), counted with the yard's bare earth,
   --  stood on by a cart's bed (Bed_Fits).  Only earth is made stone (rock stays rock).
   --  **The stable stands as it did, and is walled then** (as the square is used while its walls go up):
   --  whoever is at an extra task lays them, across the ground as a column is made level, with stone
   --  brought as the square's walls' is (from a stockpile what the houses do not want, else prised off
   --  a boulder in reach).  Read from the ground as it lies (Pen_Walls_Left: once a colony second):
   --  nothing of it is kept, so a stable that stood already in a saved game is walled too, and a bank
   --  bared later (a path laid beside it) when it is.  What it does not do: a stair.
   --  Since 2026-12-11 it is one routine for every zone made level (For_Zone_Wall: a stockpile made one
   --  level is walled by it too, Set_Pile_Walls, below), asking the zone its floor's row, how deep to look,
   --  whether timber over its ground is its own and whether a tree rooted in the land beside it is read
   --  where that land will lie once the tree is felled: the stable's walls are the same blocks, in the same
   --  order, laid by its own builders as before.
   --  Set_Stable_Walls (False), --no-stable-walls: its banks left bare, as before.  Not saved.
   procedure Set_Stable_Walls (On : Boolean);
   function Stable_Walls return Boolean;
   --  **A tree rooted in the land beside a stable is read at its foot** (2026-12-12; John, of the same reading
   --  mended for stockpiles the day before and left for the stable: "why is gound considered lower around a
   --  tree? ... That makes no sense").  A trunk goes two blocks into the ground and its blocks are timber, not
   --  the land's: looking down for the land's top, the walls' rule read past them and took the earth under the
   --  roots, two blocks low, so the stable's edge column beside such a tree stood "more than a block over the
   --  land beside it" on level ground and was walled two rows deep, its top made stone.  Now the land under a
   --  tree rooted there is read where it will lie once the tree is felled and its stump taken out
   --  (Land_Under_Roots), as a stockpile's is: level ground beside a tree is level ground.
   --  Set_Stable_Roots (False), --no-stable-roots: read two blocks low, as before.  Not saved.
   procedure Set_Stable_Roots (On : Boolean);
   function Stable_Roots return Boolean;
   --  **The ground between it and a path beside it** (John, 2026-12-05, of a stable whose building stands
   --  along the square's own path: "in the photo you can see a gap between the stables and the pathway").
   --  A box is drawn to a path along its front; its sides and its back lie where they fall, and a path that
   --  runs beside one of them is a block column or a metre off, the strip between nobody's: turf, a bush
   --  left on it.  With the stable's ground (built flat, the whole of its box) the band makes that strip
   --  the path's: every block column within Verge_M of a side or the back of its box that is nobody's, with
   --  a path's column no further than that out from the box, is brought to that path's row as it lies, what
   --  grows on it cut, and trodden as the path is.  Where its ground is more than Verge_Step_B rows from the
   --  path's it is a bank, and left; a tree on it is left.  A step where the stable's level and the path's
   --  differ stays, at the box's edge.  Nothing of it is kept: it is read from the zones and the paths as
   --  they lie while the stable's ground is made, so a path laid beside a stable that already stands is not
   --  met (said, not built).  First values of mine.
   --  Set_Stable_Verge (False), --no-stable-verge: the strip left as it lies, as before.  Not saved.
   Verge_M      : constant := 1.0;
   Verge_Step_B : constant := 2;
   procedure Set_Stable_Verge (On : Boolean);
   function Stable_Verge return Boolean;
   --  **The ground between a path and a zone beside it is the path's to lay: one rule for every zone**
   --  (John, 2026-12-06, of the call whether the stable's rule above should hold beside other zones and for
   --  paths laid later: "let's make all building consistant ... whats within each zones footprint can have
   --  it's unique properties of how it's built and what it needs, but the way everything meshes together
   --  needs a binding doctrine to hold it all together"; docs/conventions/zones_meeting.md has the doctrine).
   --  **What is within a zone's ground is the zone's; what lies between a zone and a path beside it is the
   --  path's.**  Every block column that is nobody's (no zone's, no path's own strip, not of the strip kept
   --  for the square's wall), beside a stretch of path and no further than Verge_M from its strip's edge,
   --  with a zone's ground beginning squarely beyond it within that Verge_M and no other path between, is
   --  work of that stretch's metre: laid with it, at the row the strip's column beside it lies at, what
   --  grows on it cut, what stands over it cleared, trodden as the path is.  Where its ground lies more
   --  than Verge_Step_B rows from the strip's it is a bank, and left; rock, a trunk or water is left.
   --  It is read from the zones and the paths as they lie, as all of a path's work is (Refresh_Path): so
   --  it holds for every kind of zone, for a path laid after the zone and a zone put down after the path
   --  (the stretches are all read again when the zones change), and a strip dug up is laid again.  Whoever
   --  lays paths lays it.  While it is on, the stable's own rule above stands down (Set_Stable_Verge acts
   --  only with this off).  First values of mine, shared with it.
   --  Set_Path_Verge (False), --no-path-verge: the strip left as it lies (and the stable's rule as it
   --  was).  Not saved.
   procedure Set_Path_Verge (On : Boolean);
   function Path_Verge return Boolean;
   type Path_Verge_View is record
      Columns  : Natural := 0;     --  block columns between a path and a zone beside it
      Laid     : Natural := 0;     --  of them: at their strip's column's row, and path
      Stepped  : Natural := 0;     --  path, a row or more off that row
      Left     : Natural := 0;     --  earth still to lay
      Bank     : Natural := 0;     --  more than Verge_Step_B rows from it: left
      Standing : Natural := 0;     --  rock, a trunk, water, something built, or no path's ground beside it: left
      Made     : Natural := 0;     --  (how many the rule has laid since the colony was set up or loaded)
   end record;
   function Path_Verge_Count return Path_Verge_View;
   --  **How much path lies across a stretch** (a measure, for colony_run --width-stats: nothing of the
   --  colony reads it; Set_Paths_Beside, the road).  At the point Along_M metres from the beginning of
   --  stretch K: out from its middle line to either side while the ground is a path's strip (any
   --  stretch's) or a block column squarely between the strips of two stretches that run side by side;
   --  metres, to the eighth, Path_Across_Most_M to a side at the most (at a crossing it goes on along the
   --  other path).  One path: 1 m squarely, 0.9 aslant.  Two side by side: 2 m, 1.9 aslant.
   Path_Across_Most_M : constant := 3.0;
   function Path_Across (K : Positive; Along_M : Float) return Float;
   --  **How two paths meet** (a measure, for colony_run --join-stats: nothing of the colony reads it; the
   --  rule set of 2026-12-12, rule 6: "Paths that run together join along their length and cross on one
   --  level").  Read from the ground as it lies, never asking whose a path is: every pair of block columns
   --  beside each other whose tops are both trodden (a path's footpath or its stone) and no zone's, the
   --  second lying from the first a block along the way their stretch runs or a block straight across it
   --  (squarely beside it on a path that runs squarely, cornerwise on one that runs aslant: so that the two
   --  are compared at one place along the path; a block column squarely beside another on a path aslant lies
   --  a step along it as well, and on rising ground half of those are a block apart whatever is built), by
   --  what the two are to the paths:
   --    Along, Across: both on the strip of one stretch, along it or across it (a path's own steps: what
   --                   the others are read against);
   --    Beside:        straight across from each other on the strips of two stretches that run side by
   --                   side, or one of the two a block column between two such strips (the join along
   --                   their length);
   --    Beside_Held:   those of them of which one is of the square's own path, which lies at its floor's
   --                   level or as its ground lies and is never moved to meet another, or is topped with
   --                   stone (said apart: what stands between such a pair is the square's to wall);
   --    Crossing:      both on the strips of two stretches that do not run the same way (where two cross,
   --                   or a corner of one path);
   --    Meeting:       on the strips of stretches with none in common that do not run side by side (one
   --                   path's end against another's side);
   --  and of each how many lie at one row, a block apart, and two blocks or more apart (half a metre: the
   --  most one climbs).  A stretch on none of the grid's eight ways is read squarely, by its quarter metres.
   type Path_Join_Kind is (Join_Along, Join_Across, Join_Beside, Join_Beside_Held, Join_Crossing, Join_Meeting);
   type Path_Join_Row is record
      Pairs  : Natural := 0;
      Level  : Natural := 0;     --  at one row
      Step   : Natural := 0;     --  a block apart
      Jump   : Natural := 0;     --  two blocks or more
      Most   : Natural := 0;     --  the most, in blocks
      Most_X, Most_Y : Integer := 0;     --  (where: the first block column of that pair)
   end record;
   type Path_Join_View is array (Path_Join_Kind) of Path_Join_Row;
   function Path_Join_Count return Path_Join_View;
   --  **What stands at every zone's edge** (a measure, for colony_run --edge-stats: nothing of the colony
   --  reads it; John, 2026-12-06: "we already have the rules for how things are built on different level
   --  terrain").  Read from the ground as it lies, by kind of zone (and a stockpile's by whether it is the
   --  stockyard): every side of a block column of a zone's ground that faces a column not that zone's;
   --  of those, where the land beside stands more than Retain_Over_B blocks over the zone's ground or
   --  under it (the land's own top on both: no fence's, wall's or roof's block, no trunk, boulder or
   --  plant; and since 2026-12-11 the land beside read as the walls' rule reads it, a boulder's top the
   --  land's and, under a tree rooted there, the row its roots will be earth at once it is felled: read
   --  without them, a face a boulder or a tree's roots stood against was counted a bank of bare earth;
   --  looked for up to sixteen rows over, and since 2026-12-11 at a stockpile's edge up to
   --  Flat_Most_B and two, so that a bank of one cut as deep as it is cut reads at its height); and of
   --  those, where every block that shows on that step, the higher column's top with it,
   --  is laid stone (a wall, a stair), where none is earth (rock as the land has it, boards, or stone
   --  under a top that is a path's own), and where earth shows (a bare bank).
   type Zone_Edge_Row is record
      Zones        : Natural := 0;     --  zones of the kind
      Sides        : Natural := 0;     --  sides of their ground's block columns that face a column not theirs
      Over, Under  : Natural := 0;     --  of them: the land beside more than Retain_Over_B over, and under
      Stone        : Natural := 0;     --  of those: all laid stone
      Rock         : Natural := 0;     --  no earth showing, and not all laid stone (rock, boards, a path's top)
      Bare         : Natural := 0;     --  earth showing
      Bare_By_Path : Natural := 0;     --  (of the bare ones: within half a metre of a path's strip)
      Bare_Most    : Natural := 0;     --  (the highest of the bare ones, in blocks)
      First_X, First_Y : Float := 0.0; --  (where the highest bare one is, and its step: over is positive)
      First_Step   : Integer := 0;
      First_Top, First_On : Castle.Blocks.Material := Castle.Blocks.Air;   --  (that step's top block, and what stands on it)
      Bare_Top_Only : Natural := 0;    --  (of the bare ones: stone or rock all the way under a top of earth)
      Bare_Grown   : Natural := 0;     --  (of the bare ones: a bush, a trunk or a boulder stands on the top)
   end record;
   type Zone_Edge_View is array (Zone_Kind, Boolean) of Zone_Edge_Row;
   function Zone_Edge_Count return Zone_Edge_View;
   type Verge_Count is record
      Columns, Laid, Bank : Natural := 0;     --  columns total, laid at path height in earth or stone, left as a bank
   end record;
   function Stable_Verge_Count return Verge_Count;     --  (a measure: counted now)
   --  **A zone's ground made at its path's height** (John, 2026-11-27: "we need
   --  to fix the zone height, instead of filling in a couple of blocks it
   --  brings the entire zone down a block level", and, asked which zone: "the
   --  zone height applies to the hovels, stable, and stockyard for now, so it
   --  doesn't get built under the path when raising it is the preferred method,
   --  zones on a downward slope get a different treatment, but the photos show
   --  the serfs digging a pit for stuctures when simply filling the holes to
   --  the paths height is preferred").  **Its path's height is one reading**:
   --  the row the path will lie at once it is laid, asked of the laying itself
   --  (Lay_Metre told to say and not to lay), so that what is placed beside a
   --  path still to lay and the laying of it go by the same row.
   --    * **A hovel** (and a storehouse whose floor the land chose): its floor,
   --      chosen as before, is raised to its path's row where its way comes to
   --      it (a hovel drawn turned on its own ground: where its way as drawn
   --      comes to it) if it lies under that and **only holes are filled by
   --      it**: with the floor there no block column of its site is filled
   --      deeper than Zone_Fill_Deep_B, and the earth its low ground takes over
   --      what is dug off its site is no more than a block for every
   --      Zone_Earth_Share columns of the site (that much earth comes from
   --      nowhere: a site's fill has no ledger, the liberty its builders have
   --      always had); where the path's own row is too much, to one block under
   --      it (a step, not a stair: Retain_Over_B) on the same two tests; else
   --      it is left where it was chosen.  Raised, its door's way is made to
   --      the path's row to be.  Where it stands, and whether it can, are
   --      decided before any of this, as before.
   --    * **A stockyard whose floor its path gives** (his word of 2026-11-22:
   --      the path's row at the lower corner of its front): where its path lies
   --      within Zone_Climb_B at the two ends of its front, the higher end's
   --      row, so that no corner lies under its path, its way in level; where
   --      the path climbs more, as he ruled.  The rows are the path's to be.
   --    * **The stable built flat**: its level is the higher of the row it had
   --      (the middle of its yard's first half metre) and the highest row of
   --      its path to be along its front, where that path lies within
   --      Zone_Climb_B along it and the fill passes the hovel's two tests; it
   --      is fixed when the stable is placed and kept with it (saved, blob 56:
   --      level), since its blueprint and every place in it go by it.
   --  **Ground that falls away from its path** (the tests fail: his "zones on
   --  a downward slope get a different treatment") **and ground that rises
   --  from it** (the floor over its path: cut into the hill) **are left
   --  exactly as they were made.**  The three numbers are first values, his to
   --  tune.  Saved (blob 56).  Set_Zone_Level (False), --no-zone-level:
   --  every level chosen as before.
   Zone_Fill_Deep_B : constant := 3;      --  no column filled deeper than this (0.75 m)
   Zone_Earth_Share : constant := 4;      --  a block of earth from nowhere for every so many columns, no more
   Zone_Climb_B     : constant := 1;      --  a path "about level" along a front: its rows within this
   procedure Set_Zone_Level (On : Boolean);
   function Zone_Level return Boolean;
   --  **A zone's ground against its path** (a measure, for the tools:
   --  colony_run --level-stats).
   --  Of a hovel or the storehouse as it was begun, and of the stable as it was
   --  placed (kept for the tools alone: not saved, so not Known after a load):
   --  the row of its floor's top; its path's row there as the land lay (Land)
   --  and as the path was to be laid (To_Be: the row Lay_Metre would lay each
   --  column at, asked of Lay_Metre itself), at its door (0; a hovel drawn
   --  turned on its own ground: where its way as drawn comes to its path, 1)
   --  and, a stockyard's or the stable's, at the lower and the higher of its
   --  front (1, 2: a stockyard's two ends as its design counts them; the
   --  stable's lowest and highest, with its middle row at 0); and the earth its site's block
   --  columns take with the floor where it is (At_Floor) and at its path's row
   --  to be (At_Path; Under: its columns one row under that, two, ... nine or
   --  more).  Why: what the rule above makes of it (said whether or not the
   --  rule is on), Was the floor's row as the rules of before chose it, To the
   --  row the rule puts it at (-1: left).  Path_Rows: a path's block columns
   --  as they lie now.
   type Level_Why is
     (Unread, No_Path, Level_With, Over_Path,          --  nothing to raise: no path read; at its path's row; over it
      Raised, Raised_Near,                              --  raised to its path's row; to one block under it
      Too_Deep, Earth_Short, Path_Climbs);              --  left: a column filled too deep; too much earth; the path climbs
   type Level_Rows is array (0 .. 2) of Integer;
   type Under_Count is array (1 .. 9) of Natural;
   type Earth_Tally is record
      Columns       : Natural := 0;          --  block columns of its site
      Cut_C, Fill_C : Natural := 0;          --  those dug off, those filled
      Cut, Fill     : Natural := 0;          --  blocks dug off, blocks filled
      Deep          : Natural := 0;          --  the deepest fill, in rows
      Deep_Cut      : Natural := 0;          --  the deepest cut, in rows
   end record;
   type Level_View is record
      Known    : Boolean := False;
      By_Path  : Boolean := False;           --  a stockyard whose floor its path gave (Floor_By_Path)
      Floor    : Integer := -1;
      Row      : Integer := -1;              --  its path's row to be, where its floor is judged (-1: none read)
      Why      : Level_Why := Unread;
      Was      : Integer := -1;
      To       : Integer := -1;
      Lot_Floor : Integer := -1;             --  a hovel's: the floor its lot was laid out for (-1: not known)
      Land     : Level_Rows := [others => -1];
      To_Be    : Level_Rows := [others => -1];
      At_Floor : Earth_Tally;
      At_Path  : Earth_Tally;
      Under    : Under_Count := [others => 0];
   end record;
   type Path_Rows is record
      N, Laid     : Natural := 0;            --  block columns read, and those that are laid path
      Lo, Mid, Hi : Integer := -1;           --  the lowest, the middle one and the highest of their tops
   end record;
   --  (the row a path's block column will lie at once it is laid: its top where it is laid, the row its
   --  metre would be laid at now where it is still to lay; -1: no column a path is or will be laid on)
   function Path_Row_At (X, Y : Integer) return Integer;
   function House_Level (H : Positive) return Level_View;
   function Stable_Level return Level_View;
   --  (its path past its door's way, K = 0, or past the way at an end of a stockyard's front, 1 and 2;
   --  along its whole front; a hovel drawn turned: where its way as drawn comes to its path)
   function House_Path_Door (H : Positive; K : Natural := 0) return Path_Rows;
   function House_Path_Front (H : Positive) return Path_Rows;
   function House_Path_Drawn (H : Positive) return Path_Rows;
   function Stable_Path_Front return Path_Rows;
   function Stable_Floor return Integer;      --  (the row of the top of the stable's ground built flat; -1: none)
   --  **The night in the stalls** (his answer of 2026-11-25, evening: "Leave
   --  them in the pen, you can have them go inside at night and come out in
   --  the monring themselves when they get fed"): with its stalls, at the
   --  band's bed hour (Bed_Hour) each horse in the pen walks into its own stall
   --  by itself (the first horse the first stall, from the entry way, the
   --  second the second: to a metre before its open side, then in, to stand in
   --  its middle facing its back wall), Horse_Walk_M a colony second; from the
   --  band's waking (Wake_Hour) it walks out by itself to its place in the pen
   --  once it is fed: once the trough holds its day's straw (Horse_Sheaves),
   --  and it eats there, in the pen (none in a stall).  A horse led or in a
   --  cart's shafts goes where it is taken, and is out.  Its night, its leg and
   --  where that leg ends are saved (blob 51).  Set_Stable_Night (False),
   --  --no-stable-night: they stay in the pen day and night.
   Horse_Walk_M : constant := 1.0;
   procedure Set_Stable_Night (On : Boolean);
   function Stable_Night return Boolean;
   --  **The stockhands' rounds with the horses** (his words of 2026-11-28, "the stockhands take care of the
   --  horses for now, because they will get them in the morning and put them away at night", and his "go"
   --  to "a morning and evening routine").  With its stalls (and the night in them on), once the storehouse
   --  has a stockhand, a stockhand with its hands empty puts the horses away: from Round_Evening_H before
   --  the band's bed hour it goes to each horse in the pen, takes it by the halter and leads it to a metre
   --  before its stall's open side, from where it walks in to stand in its stall; and gets them in the
   --  morning: from the band's waking, once the trough holds a horse's straw, it goes to before its stall,
   --  the horse comes out to it, and it leads it to its place in the pen.  The horses no longer go in and
   --  come out by themselves while there is a stockhand, but for a horse nobody has come for by the bed hour
   --  (it goes in, as before) or by Round_Late_H after the band's waking (it comes out, as before); with no
   --  stockhand, as before.  Set_Horse_Rounds (False), --no-horse-rounds: by themselves, as before.  Saved
   --  (blob 60).  First values of mine: the two hours before bed (with one, the stockhand beside the square at
   --  45 degrees was most evenings still on a porter's errand for water when the bed hour came); the three
   --  hours after waking.
   Round_Evening_H : constant := 2.0;
   Round_Late_H    : constant := 3.0;
   procedure Set_Horse_Rounds (On : Boolean);
   function Horse_Rounds return Boolean;
   function Horses_Put_Away return Natural;   --  (measures, not saved: horses led into their stalls by a stockhand,
   function Horses_Got_Out return Natural;    --  led out of them to the pen, and gone in or come out by themselves
   function Horses_By_Themselves return Natural;   --  while a stockhand stood)
   --  **Beside a path at 45 degrees** (John, 2026-11-25: "Do the same thing as
   --  we have done will all zones that get built on a 45 degree path"; and
   --  2026-11-27: "Also we need to get the stable zone to the 45 degree
   --  placement as well like the other zones currently it's blocked").
   --  Set_Stable_Turn (True), on by default (the game draws it turned, and
   --  points at it where it is drawn; --no-stable-turn: the refusal as it
   --  was, Stable_Aslant): a stable with
   --  its stalls, built flat, is put down beside such a path, its box along
   --  the path as a stockyard's is.  Its yard, its pen, its fence, its
   --  trough's place, a horse's place and a cart's lane are laid out in the
   --  box's own frame, as ever, on the map's block columns that lie in it.
   --  **Its building is one turned piece** (his ruling of 2026-11-19): its
   --  blocks stand square to the grid, in the pen (their middle nearest the
   --  place Stand_Mid_U, Stand_Mid_V of the box: clear of the yard, the fence
   --  and the zone's edge, with a block to spare), and it is drawn an eighth
   --  of a turn round, about a point worked out so that it is seen exactly
   --  where the plan has it, its left wall on the zone's edge and its front
   --  on the yard's back.  It is refused (Stable_Blocked) unless both grounds
   --  are the zone's: where its walls stand and a block round them, and under
   --  it as it is drawn with a metre before each of its openings.  The floor
   --  is laid under it as drawn.  The fence is the pen's outermost columns
   --  0.36 m deep (a ring a block deep, aslant, touches corner to corner).
   --  The trough is the zone's columns under its place as drawn, planks of
   --  the state Castle.Blocks.Piece, as a slanting cart's bed is.
   --  **Once it stands the feet go by it as it is drawn** (Walk_Drawn, from
   --  the zone's Built, which is saved): its walls, its two walls between the
   --  stalls and its trough each a piece that shuts, its door and its doorway
   --  onto the pen held open; and the ground where its blocks stand is level
   --  at its floor's row whatever stands there (the box of its walls and a
   --  block round, drawn in to the walking map's cells).  Until then the band
   --  builds it by the blocks as they stand.  What is seen of it (the trough,
   --  the place for straw, the doorway a horse is led through, a stall) is
   --  asked where it is drawn.  The switch is asked when a stable is placed
   --  and never after: a stable aslant is known by its zone's way, whatever
   --  the switch says (saved, blob 57).  The horse shelter without stalls and
   --  a stable not built flat stay refused beside such a path.
   --  **Its carts** are drawn into its slanting yard as into a straight one,
   --  each set down along a lane of the yard with its bed aslant along it
   --  (Cart_Rec.Slant: the block columns whose middles lie in the bed turned
   --  an eighth of a turn, saved, blob 55; a train's place keeps it too).
   --  **When it stands** whoever is then where a wall of it is drawn (its
   --  blocks stand square in the pen, so free ground by them is a wall as it
   --  is drawn) steps to the nearest place of its ground at its level that is
   --  no wall of it as drawn and not its fence (Stable_Stands).
   --  **Its fence in pieces**: each post one block column, its rails' blocks
   --  laid as pieces and drawn straight from post to post (Pen_Rails), as a
   --  stockyard's fence along its path is.
   Stand_Mid_U : constant := 4.7;        --  where its blocks stand: metres along the box, and
   Stand_Mid_V : constant := 7.5;        --  back from its path's edge (first values)
   procedure Set_Stable_Turn (On : Boolean);
   function Stable_Turn return Boolean;
   --  (A measure, for the runner and the checks; nothing kept.)  Of a stable beside a path at 45 degrees:
   --  whether (X, Y) lies in a wall of its building as drawn (its walls, the walls between its stalls,
   --  its trough), once the feet go by the drawing; and how it lies on the grid.
   function Stable_Wall_At (X, Y : Float) return Boolean;
   function Stable_Fence_At (X, Y : Float) return Boolean;      --  (and: on a block column of its pen's fence)
   type Stable_Stats_View is record
      Aslant     : Boolean := False;     --  there is one
      Walked     : Boolean := False;     --  it stands: the feet go by it as drawn
      Columns    : Natural := 0;         --  its ground's block columns,
      Off_Level  : Natural := 0;         --  those whose top is not the row under its level
      Fence      : Natural := 0;         --  the enclosure including the bank, in block columns
      Banked     : Natural := 0;         --  those closed by solid ground
      Fence_Pieces : Natural := 0;       --  in so many pieces, touching side to side (1: whole)
      Stand      : Natural := 0;         --  the columns its building's blocks stand in, and a block round,
      Stand_Off  : Natural := 0;         --  those of them not the zone's ground, in the yard or on the fence
      Clash      : Natural := 0;         --  fence, trough or bed columns where a wall of it stands
      Trough     : Natural := 0;         --  its trough's block columns,
      Trough_Off : Float := 0.0;         --  the furthest of their middles from the middle of its place as drawn (metres)
      Map_Fence  : Natural := 0;         --  fence columns in a cell the walking map takes from where it stands
      Drawn_Off  : Float := 0.0;         --  the furthest a corner of it is drawn from the plan's (metres)
   end record;
   function Stable_Stats return Stable_Stats_View;
   function In_Stall (K : Positive) return Boolean;   --  horse K stands in its stall
   type Pen_View is record
      Blocks, Laid : Natural := 0;           --  its fence's and its building's blocks, all told and laid
      Beds_Left : Natural := 0;              --  stalls awaiting straw after the pen is enclosed
      To_Remove : Natural := 0;              --  former end frame and fence after closing the new pen
      Logs, Logs_Got : Natural := 0;         --  the logs they take, and those brought to it
      Sheaves, Sheaves_Got : Natural := 0;   --  the sheaves they take, and those brought to it
      Ground_Left : Natural := 0;            --  block columns of the building's ground still to make level
      Stones, Stones_Got : Natural := 0;     --  the stones its banks' walls take, and those brought to it (Set_Stable_Walls)
      Wall_Blocks, Wall_Laid : Natural := 0; --  the blocks of those walls, as the ground lies now, and those laid
   end record;
   --  A new stable grows behind its cart yard in three-metre bays. The
   --  two-bay site is the minimum. Older surveys keep their level pens.
   procedure Set_Pastures (On : Boolean);
   function Stable_Capacity (Z : Natural) return Natural;   --  bays on the plan
   function Open_Stalls (Z : Natural) return Natural;        --  usable now, including the old shed during an extension
   function Stable_Demand return Natural;   --  stalls still wanted on a newly selected site
   function Stall_Home (K : Positive) return Natural;   --  built stall assigned, zero if still outdoors
   function Pen_At (Of_Z : Natural := 0) return Pen_View;          --  the stable's (nought: no stable)
   --  **Its ground, counted** (a measure, for the stable's line of the log and
   --  the checks: nothing of the colony reads it; John, 2026-11-27: "There is a
   --  gap in the fence, we need to beat the ground outside the fence"): the
   --  block columns of its box and those of them that are its ground; the
   --  block columns round its pen, by its box alone, where its fence is to
   --  stand (the box's ends and back and the yard's back beside the building),
   --  those of them on which every block of the fence is laid, and those
   --  that are water (no fence stands in water); the block columns of its
   --  yard, by its box alone, and those of them that are its ground with a top
   --  of bare earth (Dirt, or a path's) and nothing growing on it; and the
   --  blocks of bush over its box.
   type Stable_Ground_View is record
      Box, Its               : Natural := 0;
      Rim, Fenced, Rim_Water : Natural := 0;
      Banked, Enclosed       : Natural := 0;  --  columns kept for a bank and those still closed by it
      Yard, Yard_Bare        : Natural := 0;
      Bush                   : Natural := 0;
   end record;
   function Stable_Ground (Of_Z : Natural := 0) return Stable_Ground_View;   --  default to the crew's site
   --  **Whether one can walk out of it** (a measure too, for the runner's
   --  --box-stats; searches for ways: not for every line): the block columns of
   --  its box a serf could stand on (earth or rock, or a floor, with a serf's
   --  height of room over it: at its level where it is built flat, else on the
   --  ground found near it; not the top of a fence or of a stump), and of those the ones from which no way leads to the
   --  stake as a serf standing there would look for it (Castle.Nav.Plan from
   --  the place: from the floor of the walking map nearest it); First: the
   --  first of those.
   procedure Stable_Ways (Places, No_Way : out Natural; First : out Vec3);
   --  **The horses in it** (his "for the horses ... a small pen for
   --  grazing"): once it stands, each horse that is not in its pen, in no
   --  cart's shafts and led by nobody, is led there by one of the band at an
   --  extra task (on Think's list), as the horses were led in at the arrival:
   --  its leader walks to stand before it (Horse_Back_M ahead of its middle,
   --  else round it), takes it by the halter, and leads it through the
   --  building to a place of its own in the pen (Pen_Spot: behind it, the two
   --  apart), where it is left, grazing (it needs nothing: drawn only).  A
   --  horse in the pen stays in it (Keep_Horses): where any of its length
   --  would lie on the fence or outside, or by a cart's bed, it walks to the
   --  nearest place in the pen clear of those.  Its leader goes back to its
   --  work.  Set_Stable_Horses (False), --no-stable-horses: the horses stay
   --  where they are, as before.  Not saved.
   procedure Set_Stable_Horses (On : Boolean);
   function Stable_Horses return Boolean;
   function In_Stable (K : Positive) return Boolean;   --  horse K stands in the stable's pen
   --  **The carts kept there** (his "the carts can be drawn and stored there
   --  as well", and of the layout "an area in front the stables to park the
   --  carts"): once it stands, each cart standing outside its yard is drawn
   --  in by a horse a serf leads, as at the arrival, by one of the band at an
   --  extra task, before any horse is led in alone: its leader takes the
   --  free horse nearest the cart (from the pen or wherever it stands), leads
   --  it along the cart's side to before its shafts and backs it into them
   --  (Back_In_S), and leads horse and cart into the yard to the cart's
   --  place there (Pen_Cart_Stand: along one of its two lanes, its bed square
   --  to the grid along the yard, the back lane first, so the second never
   --  comes in across the first; a straight line in from a metre behind it to
   --  where its horse is led out, Cart_Room_M either side, in the box's
   --  length; the way the nearer from where the cart stands), walked straight
   --  in along that line; the cart is set down there, the horse led on out of
   --  its shafts and through the building to its own place in the pen.  The lord's cart is not taken while a storehouse
   --  stands whose stockman is to bring it there with salt still in it; once
   --  it stands in the yard with no salt in it, the stockman does not take it
   --  back.  Where a cart cannot be got at, or no place in the yard takes it, it
   --  stays where it is (the trip is not tried again by that member for
   --  Cart_Trip_Wait_S).  Set_Stable_Carts (False), --no-stable-carts: the
   --  carts stay where they are, as before.  Not saved.
   Back_In_S        : constant := 2.0;
   Cart_Trip_Wait_S : constant := 600;
   procedure Set_Stable_Carts (On : Boolean);
   function Stable_Carts return Boolean;
   --  **Fed there** (his "a small pen for grazing and feeding", and of the
   --  layout "a small place to stage hay/staw, and a trough to feed the
   --  horses"; his document's stable hand feeds them "grain|straw 2"): a trough
   --  of plank in the pen against the building's back wall, to the right of its
   --  doorway, a metre long and half a metre deep and high, built with the
   --  fence; and a place for straw in the yard against the building's front
   --  wall, to the right of its door.  The band keeps straw at the place: while
   --  it holds fewer than Manger_Low sheaves with what is coming and the stores
   --  have straw, one of the band at an extra task (on Think's list) brings a
   --  load from the stores (Manger_Holds at most); and fills the trough from
   --  it: while the trough holds fewer than half that, one goes to the place,
   --  takes what the trough wants, and carries it through the building to the
   --  trough.  Each horse in the pen eats Horse_Sheaves a day from the trough,
   --  a sheaf at a time (every day's seconds over that, from the colony's
   --  clock, deterministically); with none in it they graze.  An unfed horse
   --  comes to no harm (horses need nothing yet: a first rule of mine, his
   --  call).  What the place and the trough hold is saved (blob 48).
   --  Set_Stable_Feed (False), --no-stable-feed: no manger and no straw, as
   --  before.  Said when its pen is built (the manger is of its blueprint).
   Manger_Holds  : constant := 12;
   Manger_Low    : constant := 6;
   Horse_Sheaves : constant := 2;
   procedure Set_Stable_Feed (On : Boolean);
   function Stable_Feed return Boolean;
   type Manger_View is record
      Here    : Boolean := False;            --  there is one, built
      Top     : Vec3 := (0.0, 0.0, 0.0);     --  the middle of its top
      Turn    : Float := 0.0;                --  the way its path runs (its length's way in the shelter's layout
                                             --  alone: with the stalls it lies across that)
      Out_Turn : Float := 0.0;               --  the way out from the wall it stands against, into the pen,
      Long    : Float := 0.0;                --  its length along that wall and
      Deep    : Float := 0.0;                --  how far it stands out from it, metres (for what is drawn round
                                             --  it: colony_check holds the three to its blocks)
      Sheaves : Natural := 0;                --  all feed in the trough
      Hay_In_Trough, Hay_Staged : Natural := 0;    --  portions included in Sheaves and Staged
      Hay_Eaten : Natural := 0;              --  since reset, for the feed check
      Eaten   : Natural := 0;                --  sheaves the horses have eaten from it, all told (not saved)
      Staged  : Natural := 0;                --  all feed waiting in the yard
      Stage_At : Vec3 := (0.0, 0.0, 0.0);    --  (the middle of that place, on its ground)
   end record;
   function Manger return Manger_View;  --  the first stable still in use
   function Manger_At (Z : Natural) return Manger_View;
   --  Each occupied site keeps its own sheaves and trough. A second
   --  replacement without overflow horses receives no deliveries.
   --  The stable's building, for its roof cleared on the camera's ray as a house's is (Castle.Cutaway; John,
   --  2026-11-17, of the storehouse: "Storehouse needs the transparency the same as the habitations"): its
   --  walls' outer corners on its floor and its ridge's height; Has once thatch is laid on it (a house's
   --  from its roofing on).  Looked at once a step at the most.
   --  Spot-clean after turnout. Top up with one sheaf every five
   --  occupied nights. The existing layer stays usable in a shortage.
   subtype Stall_Index is Positive range 1 .. Castle.Buildings.Max_Stalls;
   --  Each bay can leave one unfinished clean-out. This is separate
   --  from a load already taken out of the rested heap for a field.
   type Loose_Litter is record
      Day : Natural := 0;
      Point : Vec3 := (0.0, 0.0, 0.0);
   end record;
   type Spill_List is array (Stall_Index) of Loose_Litter;
   type Cleanout_View is record
      Yard, Bay : Natural := 0;
      Loaded : Boolean := False;
      Phase : Float := -1.0;    --  walking, or 0 .. 1 lifting or tipping
   end record;
   function Cleanout_At (I : Positive) return Cleanout_View;

   Heap_Limit : constant := 24;
   type Compost_View is record
      Fresh, Ripe : Natural := 0;
      Centre, Along, Across, Loose : Vec3 := (0.0, 0.0, 0.0);
      Dropped : Boolean := False;
      Sweepings : Spill_List;
   end record;
   function Compost_At (Z : Natural) return Compost_View;
   type Dressing_View is record
      Farm, Strip, Yard, Section : Natural := 0;
      Loaded : Boolean := False;
      Phase : Float := -1.0;  --  walking, or 0 .. 1 while lifting or spreading
   end record;
   function Dressing_At (I : Positive) return Dressing_View;

   Litter_Nights : constant := 5;
   type Litter_Wear is array (Stall_Index) of Natural range 0 .. Litter_Nights;
   type Stall_Flags is array (Stall_Index) of Boolean;
   type Shelter_View is record
      Has    : Boolean := False;
      Corner : Lot_Corners := [others => (0.0, 0.0, 0.0)];   --  (where its blocks stand; and Top_Z, Pivot and
      Top_Z  : Float := 0.0;                                  --  Turn, whenever there is a stable, Has or not)
      Pivot  : Vec3 := (0.0, 0.0, 0.0);      --  the point the building is drawn turned about, and how far
      Turn   : Float := 0.0;                 --  (radians; as House_View's): nought but for a stable beside a
                                             --  path at 45 degrees; whatever of it the game draws from its
                                             --  place (its cleared roof, its leaf) goes through them
      --  Of a stable beside a path at 45 degrees (Set_Stable_Turn): Turned, it is one; Begun, some block of
      --  its building is laid where its blocks stand (the game draws them turned from then on, and nothing
      --  else of timber, daub, thatch or plank stands there: its ground was made clear first); Walked, it
      --  stands and the feet go by it as it is drawn (whoever works at its blocks before that is drawn
      --  through its turn: Stable_Work_At).
      Turned, Begun, Walked : Boolean := False;
      Wear  : Litter_Wear := [others => 0];
      Dirty : Stall_Flags := [others => False];
      Bedded : Natural := 0;    --  completed stalls, excluding the entry and the old undivided shelter
   end record;
   function Stable_Shelter (Of_Z : Natural := 0) return Shelter_View;   --  (Of_Z: of that stable; 0: Build_Stable's)
   --  (for the game: member I is at work at, or on its way to, a block of the building of a stable beside a
   --  path at 45 degrees that is not yet walked where it is drawn, the block at Spot as it stands; whoever
   --  works at its blocks is drawn through its turn, as a turned storehouse's builder is)
   function Stable_Work_At (I : Positive; Spot : out Vec3) return Boolean;
   --  The stable's entrance, for the drawing of its leaf (John, 2026-11-27: "the stable needs a leaf at it's
   --  entrance too"; Castle.Doors has the rule): the doorway on its yard, the stalls' first opening, as a
   --  house's doorway is offered (as it stands: Stable_Shelter's Pivot and Turn say how it is drawn).  Its
   --  foot is at the jamb on the zone's edge, away from the doorway onto the pen.  Hung once the blocks of
   --  its two jambs and of its lintel are laid, and no longer when one of them is gone; never on the horse
   --  shelter of before the stalls (a zone placed with Set_Stable_Stalls off: it had none), nor where no
   --  building is built (Set_Pen_Fence off).  The doorway onto the pen and the stalls' open sides have no
   --  leaf.  Nothing here is saved or simulated.
   function Stable_Doorway (Of_Z : Natural := 0) return Doorway_View;   --  (Of_Z: of that stable; 0: Build_Stable's)
   function Led_Step_Most return Float;
   function Tow_Turn_Most return Float;
   --  (a measure, not saved: the most a cart in tow behind a horse led after the arrival has turned in one
   --  step since the program began, degrees; on a curve of four metres at a lead's pace about one)
   --  (a measure, not saved: the furthest a horse led after the arrival, or a cart in tow behind it, has
   --  been moved in one step since the program began, metres; at a lead's pace a step is some 7.5 cm)
   --  **Room round the cart** (John, 2026-11-23: "some clipping issues where
   --  the cart or goods are placed on top of each other", with a picture of
   --  a sack under its wheel).  Nothing was put on a place under its bed;
   --  but the cart as it is drawn reaches past its bed, a wheel to either
   --  side of it and its shafts before it, over the places beside and before
   --  the two it stands on.  Nothing is put on those either: the two places
   --  to either side of its bed, and the two its shafts lie over (six places
   --  more).  What lies there already stays until it is taken.  Where the
   --  cart goes and stands is untouched (his word of 2026-11-22: "leave the
   --  cart doing whatever it's doing right now").  Set_Cart_Room (False),
   --  --no-cart-room: as before.  Not saved.
   procedure Set_Cart_Room (On : Boolean);
   function Cart_Room return Boolean;
   --  **A walker is at the height of the place it steps into as it steps
   --  into it** (2026-11-23, found when the stockpile's places were made
   --  level: of 2,540 serf-seconds in eighteen days of the game as it is
   --  played with someone standing still and a block of the ground in its own
   --  block column at its feet, nearly all were at the stockpile, eating or
   --  looking for work, a block deep).  A way is a line of points, one
   --  wherever the height changes: the first eighth of a metre inside the
   --  next place of the walking map (Castle.Nav.Line).  Between two points a
   --  walker kept the height of the one it had left, so for that eighth it
   --  walked in the step it was climbing, and whoever stopped there (one
   --  stops as soon as its work is within reach, so the same few centimetres
   --  past the same edge every time) stood in it until it next walked.  Now
   --  it has the next point's height from where it enters that point's
   --  place.  Set_Step_At_Edge (False), --no-step-at-edge: as before.  Not
   --  saved (nothing to save: it is where the feet are put, each step).
   procedure Set_Step_At_Edge (On : Boolean);
   function Step_At_Edge return Boolean;
   --  **A stockpile is one level** (John, 2026-11-23, of "flatten a stockpile
   --  whole, or each place by itself?": "flatten the stockpile, let's just
   --  make this easy for ourselves").  Where a stockpile is put down, all its
   --  ground is brought to one level, at once and by nobody (as a place was
   --  made level), and every place of it has that height.
   --
   --  **The level of a stockpile put down whole is read at its front path,
   --  by its own frame, once, as it is put down** (2026-12-11, John's "The
   --  stockpiles are to be flattened now"; the stable's reading of
   --  2026-11-27 made one routine for any zone put down whole, so that the
   --  stable's is the same reading to the row): the middle one (the lower of
   --  two) of the tops of its ground's first half metre from its front path,
   --  as its ground was taken; raised to its front path's highest row to be
   --  where that path lies within Zone_Climb_B along its front and only holes
   --  are filled by it (Set_Zone_Level, the stable's two tests).  No path
   --  beside it, no pathway round it and no road moves it: the level of
   --  before counted every block column with a path's column beside it, so a
   --  path along a side of its box took that side's columns into the middle
   --  (up a rise, colony_check: three blocks higher).  The two readings take
   --  different block columns, and part with no path along a side too: in
   --  the layouts run on 2026-12-11 (the game as it is played, north of its
   --  square, at 45 degrees, his hillside with paths side by side and
   --  without, the three over the standing cart) they give the same row; on
   --  sloping ground elsewhere they part by a block or more (put down alone:
   --  by the square at 1222 1050 at 18.50 m for 18.25, by the one at 950 1250
   --  at 52.50 for 51.50).  With none of its ground in that half metre, the
   --  level of before.  The line that says it was made one level says which
   --  reading it was (Flat_Note.Reading).
   --
   --  **A stockpile zoned by dragging keeps the level of before**: the
   --  middle one of its ground's block columns that have a path's column
   --  beside them (the lower of two), so that it is walked into from its
   --  path; with no such column, the middle one of all its ground.  (Counted
   --  over 58 stockpiles as the land lay, `colony_run --flat-scan` with the
   --  rule off: at the middle of all the ground none of the front lay within
   --  two blocks of its path at 4 of them, and John's own had no way in from
   --  its path; at the lowest of the front the cut is deeper for less of the
   --  front.  Built: all of the front within two blocks of its path at 46,
   --  half of it or more at 56, some of it at all 58.)
   --
   --  The land is cut or filled as far as Flat_Most_B blocks, **whatever it
   --  is made of** (earth, rock, a boulder, ore at the surface), and what
   --  lay on top lies on top (turf stays turf, rock rock; where a boulder is
   --  cut through or lies in the floor's top, earth: a boulder's block in
   --  the floor would be prised out of it for its stone and leave a hole
   --  under what is stored).  The stone of a boulder cut away is nobody's:
   --  it is gone, as the earth is.  (The square leaves a boulder standing
   --  and is made round it.  Left standing in a stockpile cut two metres
   --  down round it, a boulder stood on a plinth of its own earth with the
   --  places over it closed, and the earth under it stood bare when the
   --  band had prised it away; and bog iron lies in the turf of three block
   --  columns in ten at the reference stake.)  **Its banks are walled in
   --  stone** (2026-12-11; Set_Pile_Walls, below): where the land beside
   --  stands more than a block over or under it, as the stable's are and
   --  by the same rule.  No stair is built, and no column's height moves.
   --
   --  **It is all of what was marked**: its lot is planned for ground that
   --  will be one level, so it takes the ledges in its box (as far as
   --  Flat_Most_B) and a place lies on it however the land falls under the
   --  place (Plan_Lot, One_Level).  As the land lay, a ledge higher than
   --  Zone_Step_M ended it and a place needed its square metre within half
   --  a metre of level.
   --
   --  **What the zoning still leaves out inside it goes with it**: an
   --  island of ground in it (a bush stands there) is brought to the level
   --  too, and a bush goes up or down with its ground, block column by
   --  block column; leaves that hang where the floor comes up are lopped as
   --  high as a serf stands.  (Left as it lay under a floor filled in round
   --  it, such an island is a pit a serf walks into and not out of: the
   --  walking map lets one drop a metre and climb half.  A gatherer starved
   --  in one by a bush, at the square in the wood, in the first run of this
   --  rule.)
   --
   --  Left as it lies, for good: a block column further off the level than
   --  Flat_Most_B, one with something laid or built on top, one with water
   --  in what would be moved, one beside water that stands higher than it
   --  would be cut to (the water's bank), and one with something standing
   --  where the earth would go.  **A place with such a column in it is a
   --  place no more** (closed, and kept closed: Flat_Note.Shut): nothing is
   --  put half in a pond.  Left until it is free: the ground a trunk stands
   --  on (the tree stands on a pillar of its own earth, or in a hollow,
   --  until it is felled, stump and roots; then the stockpile is made level
   --  again where it stood) and the ground under a cart and a metre round
   --  it (the place is made level when the cart is gone: Level_Places,
   --  which with this rule makes every open place level as soon as it can,
   --  as far as it takes, and looks again at one a trunk was in the way
   --  of).  **Any cart's**: the stockpile is made level again where a cart
   --  stood while that cart is in tow, by where it was lifted from (since
   --  2026-12-11 every cart's; until then the lord's alone, and the kit
   --  cart's ground waited for good).
   --
   --  Whoever stands there is put on the ground as it is now, and logs or a
   --  deer lying there; every way being walked is found again.  **Where
   --  nothing of it is to move at its level, nothing is touched** (2026-12-11):
   --  its places are given their height, those that are not level yet or
   --  hold a column left for good said so, its note written, and nothing
   --  else: no stack looked through for bushes before its time, no bush
   --  lifted and put back, no way found again.  (Until then a stockpile put
   --  down on level ground had the stacks round it looked through for bushes,
   --  every walker of the band find its way again and its bushes' blocks
   --  written twice, and a run with the rule parted from one without it
   --  within half an hour of the put-down, with nothing moved; which of the
   --  three parted it was not made alone.)  A block column under a bush that
   --  is to be filled is one to move: it reads Thing_Over until the bush is
   --  lifted off it, and is filled then.  Flat_Replans counts the ways found
   --  again.
   --  **On by default since the night of 2026-12-11** (John, that day: "The
   --  stockpiles are to be flattened now"), the rule mended first: its level
   --  read at its front path, his steep refusal asked of it, nothing touched
   --  where nothing moves, every cart's ground, its banks walled (below).
   --  Set_Pile_Flat (False), --no-pile-flat: each place by itself, three
   --  blocks at the most, on ground a ledge ends, as from the afternoon of
   --  2026-11-23 to 2026-12-11 (--pile-flat, said after it, undoes it).
   --  **Saved** (blob 73, with Set_Pile_Walls): Level_Places, a felled tree's
   --  ground made level again, a place kept closed and the walls go by it
   --  every second after a stockpile is put down, so a run loaded goes on by
   --  the rule it was saved under; a save of before takes the program's (a
   --  place's height is saved, and whether it is closed).  The stockyard is
   --  not touched: its ground is its storehouse's.
   --
   --  **Off from the afternoon of 2026-11-23 to 2026-12-11** (John, of the
   --  picture of his own stockpile cut four metres into its hill: "let's go
   --  back to the stepped version, not the cut one"): the stockpile was
   --  stepped again, each place by itself, and --pile-flat gave this rule;
   --  the layouts written in those days (the reference runs' layout; the
   --  game as it was played until 2026-12-09 and every other layout that
   --  says --square-11, but the walls' own test on his hillside:
   --  docs/systems/colony.md, "A stockpile is one level", names them) say
   --  --no-pile-flat and are as they were.  Given in its place that
   --  afternoon, and kept:
   --
   --  **A stockpile is refused on ground too steep** (the same message:
   --  "let's block the players placement if it's too steep, let's say
   --  anything where a part is over 1/2 slope").  Set_Steep_Refuse,
   --  --no-steep-refuse.  Read as: some part of the ground it would take
   --  rises more than Steep_Rise_B blocks (half a metre) over a metre, along
   --  the block grid either way; or a ledge lies in it (two neighbouring
   --  block columns of its lot more than Zone_Step_M apart, which as it was
   --  ended the stockpile there).  A boulder in it and a tree's foot are
   --  not counted: they stand on a slope without being one.  Refused whole,
   --  with its reason said at the pointer ("the ground is too steep for a
   --  stockpile there ..."), dragged or put down whole.  **Asked of a
   --  stockpile that is to be one level too** (2026-12-11: his refusal is his
   --  rule as it stands, and the one-level rule had dropped it), of the ground
   --  as the land lies; its lot still takes the ledges of its box (Step_B
   --  Flat_Most_B, One_Level), so a ledge is refused there by the rise over a
   --  metre alone.  Not asked of the stockyard (its floor is its
   --  storehouse's, and has its own bounds).  --no-steep-refuse: neither,
   --  the stable's refusal with it, as before.  Not saved.
   --
   --  **A stockpile to be made one level, put down whole, is refused where its
   --  ground rises and falls more than Pile_Fall_B across its box**
   --  (Set_Pile_Fall: the stockyard's and the stable's three metres, the
   --  stable's own test of the rows its lot was planned at), with its reason
   --  said at the pointer ("its ground rises and falls more than three
   --  metres across it").  Mine of 2026-12-11, built off and put to John as a
   --  call; **on since his answer of that day** ("The stockpiles aren't meant
   --  to be built next to the square, so it's fine if they get deined, that is
   --  fine.  We aren't going to limit the player more than the elevation, but
   --  they will find out how pointless a stockpile next to square is": read as
   --  the refusal by the fall taken, and no other limit on where a stockpile
   --  goes).  --no-pile-fall: not asked, as before.  A stockpile zoned by
   --  dragging is not asked.  Not saved (it is asked where one is put down).
   Steep_Rise_B : constant := 2;
   Pile_Fall_B  : constant := 12;     --  (three metres: Stable_Fall_B)
   procedure Set_Steep_Refuse (On : Boolean);
   function Steep_Refuse return Boolean;
   procedure Set_Pile_Flat (On : Boolean);
   function Pile_Flat return Boolean;
   procedure Set_Pile_Fall (On : Boolean);
   function Pile_Fall return Boolean;
   --
   --  **A stockpile's ground is made level by the band** (2026-12-11, his
   --  answer of that night to the first of the three calls on the flattened
   --  stockpiles: "Nothing ever gets built on a click, serfs always build
   --  everything.  It gets built the same way roads do, or the square.").  As
   --  it was built that day a stockpile put down was made one level in the
   --  same instant, by nobody.  Now nothing of its ground moves when it is
   --  put down: its level is read as before (Front_Level) and its places are
   --  given that height, and each place whose square metre is not yet at the
   --  level is closed; then the band makes its ground level as it makes the
   --  stable's (his "The zone get's built flat", 2026-11-25) and lays a road:
   --  an extra task (on Think's list of reasons, after the trees that stand in
   --  it are felled), Tamp_S of work a bout, a square metre of it a bout
   --  (Pile_Bout_B block columns within Build_Reach_M and the slack of where
   --  the worker stands, the nearest first), each column dug off or filled up
   --  whole, its top as it was, a bush moved with its ground; the earth is
   --  not carried: what is dug off is trodden in and what is filled up is
   --  the site's own, as at the stable and under a road (at the square it is
   --  carried by the basketful: said to him as a difference).  **Dug in from
   --  the open side**: a column to cut is worked only once ground squarely
   --  beside it lies no more than a step over the level, and one to fill once
   --  ground beside it lies no more than a step under it, so nobody digs
   --  itself into a pit or fills a pillar under itself (with no such column
   --  anywhere, a knoll or a hollow in its middle, any is worked).  A column
   --  someone is walking over is left for the next bout; whoever stands still
   --  in one stands on its ground then, let down or lifted.  A place is
   --  opened the moment its own square metre is at the level; the stockpile
   --  is made (Zone_View.Built) once nothing of its ground is left to make,
   --  and only then is a lumber yard's campfire given its place.  What comes
   --  to be made later, where a tree stood once its stump is out, where a cart
   --  stood once it is drawn off, is the band's too: nothing is moved by
   --  nobody (Pile_Ground_Measures.At_Once counts what is).  Counted from the
   --  ground as it lies, once a colony second (Pile_Ground_Left), and nothing
   --  of it is kept but the places' heights and Built: a save with its ground
   --  part made runs on to the straight run's state.
   --  Set_Pile_Labour (False), --no-pile-labour: made one level in the instant
   --  it is put down, by nobody, as it was built on 2026-12-11 (8a39935).
   --  With the camp's labour off (Set_Labour) so too: everything stands the
   --  moment it is marked.  Saved (blob 74): a run loaded goes on by it.
   Pile_Bout_B : constant := 16;
   procedure Set_Pile_Labour (On : Boolean);
   function Pile_Labour return Boolean;
   --  (block columns of every stockpile's ground still to make level, as last counted: 0 with the rule off)
   function Pile_Ground_Left return Natural;
   --  (a measure, counted when asked: stockpile Z's)
   function Pile_Ground_Of (Z : Positive) return Natural;
   function Pile_Ground_Said (Z : Positive) return String;   --  (the first few of them, for a log: where, how far off)
   --  (measures, not saved, since the colony was set up or loaded: bouts at it, the block columns they made
   --  level and the blocks they cut off or put under; times one turned to it and went, and turned to it and
   --  found nothing it could do; stockpiles whose last column was made; and the blocks of any stockpile's
   --  ground cut off or put under by nobody, at a put-down or after: none with the rule on)
   type Pile_Ground_Measure is record
      Bouts, Columns, Blocks, Went, None, Made, At_Once : Natural := 0;
   end record;
   function Pile_Ground_Measures return Pile_Ground_Measure;
   --  Every stockpile's ground still to make level made so on the spot, by nobody (a scripted order and the
   --  checks: colony_run --later H pile-ground-now, its ground made before anything of its walls or its
   --  pathway; counted in At_Once)
   procedure Make_Pile_Ground_Now;
   --
   --  **A stockpile made one level has its banks walled in stone by the band**
   --  (2026-12-11, the second piece of his word of that day, "The stockpiles
   --  are to be flattened now": his settled rule for uneven ground, a bank of
   --  more than a block is a wall of stone (2026-11-12), not put to him again
   --  since 2026-12-06: "we already have the rules for how things are built
   --  on different level terrain").  The stable's rule of 2026-12-06 (The
   --  stable's banks, Set_Stable_Walls) made one routine for every zone made
   --  level (For_Zone_Wall in the body; docs/conventions/zones_meeting.md): it
   --  asks the zone only its floor's row (a stockpile's: the row its places
   --  lie on, which are saved), how far up and down a bank is looked for
   --  (Flat_Most_B and two rows: the deepest it is cut or filled), whether
   --  a block of timber over its own column is its own (a stockpile's: no, it
   --  is a tree's trunk, and the top under it stays until the tree is felled)
   --  and whether a tree rooted in the land beside it is read where that land
   --  will lie once the tree is felled and its stump taken out (a stockpile's:
   --  yes.  A trunk is rooted two blocks into the ground and its blocks are not
   --  the land's: read through them, the land under a tree lay two blocks low,
   --  and a level edge beside one was walled where there is no bank.  The
   --  stable's: no, its walls kept block for block as they were built).
   --  Once it is made one level: a block column of its ground at its level
   --  that stands more than Retain_Over_B over the lowest land squarely beside
   --  it is stone from its top down to that land (the fill side), and the land
   --  squarely beside it that stands more than Retain_Over_B over its level
   --  (nobody's ground, or a path's strip or verge: never another zone's, nor
   --  a strip kept for the square's wall) is stone from its top down to its
   --  level (the cut side), a path's top kept (its footpath laid, or to be
   --  laid: its pathway round it is laid over the stone).  Only earth is made
   --  stone; no column's height moves; no stair.  Whoever is at an extra task
   --  lays it (the stable has its own builders; a stockpile has none), a stone
   --  (Wall_Per_Stone blocks) a bout, standing on its floor beside the block;
   --  the stone from a stockpile what the houses do not want of it, else
   --  prised off a boulder within the band's reach, as the stable's walls'
   --  and the square's are.  The stockpile is used while its walls go up.
   --  Read from the ground as it lies, once a colony second (Pile_Walls_Left,
   --  by the second it is, so a save and the straight run count at the same
   --  step): nothing of it is kept, so a save with the walls part laid runs on
   --  to the straight run's state.  It is a reason to turn to the band's
   --  building; one who finds nothing of it it can do (no stone to be had, no
   --  way to a place on its floor beside it) goes on to its own work, so a
   --  count nobody can work holds nobody, and is not asked again for two hours
   --  of the game's clock (120 colony seconds; for want of stone ten, 600), so
   --  that the search is not made again at its every thought.  A stockpile
   --  ordered removed wants none, nor the stockyard.  What is still per kind,
   --  and the bank between two zones, are said in
   --  docs/conventions/zones_meeting.md.
   --  Set_Pile_Walls (False), --no-pile-walls: its banks left as they lie, as
   --  before.  On by default: it acts only on a stockpile made one level (the
   --  default since the night of 2026-12-11; with --no-pile-flat none is).
   --  Saved (blob 73, with Set_Pile_Flat): a run loaded goes on by it.
   procedure Set_Pile_Walls (On : Boolean);
   function Pile_Walls return Boolean;
   --  (blocks of every stockpile's walls still to lay, as last counted: 0 with the rule off)
   function Pile_Walls_Left return Natural;
   --  (a measure, counted when asked: stockpile Z's walls)
   type Pile_Wall_View is record
      Floor  : Integer := -1;        --  the row its floor's top is at (-1: none walled)
      Blocks : Natural := 0;         --  the blocks of its walls,
      Laid   : Natural := 0;         --  and those laid
   end record;
   function Pile_Walls_Of (Z : Positive) return Pile_Wall_View;
   --  (measures, not saved, since the colony was set up or loaded: blocks of them the band laid, times one
   --  turned to them and went, to lay or for stone, and times one turned to them and found nothing it could do)
   type Pile_Wall_Measure is record
      Laid, Went, None : Natural := 0;
      Dug : Natural := 0;        --  (blocks of earth dug off the ledges of walls stepped in their strips: Set_Wall_Steps)
   end record;
   function Pile_Wall_Measures return Pile_Wall_Measure;
   --  Every stockpile's walls laid on the spot, the stone from nowhere (a scripted order and the checks:
   --  colony_run --later H pile-walls-now, the walls laid before anything of its pathway)
   procedure Build_Pile_Walls_Now;
   --
   --  **A stockpile's walls stand in a strip of their own, and its paths lie beyond them** (2026-12-12;
   --  his answer of the night before to the third call on the flattened stockpiles: "Don't run the
   --  pathway over the stone."; his ruling of 2026-11-21 for the square: "the area of a special zone is
   --  kept whole: a retaining wall stands outside it, on its edge, and the path lies beyond the wall, the
   --  overall size changing").  As it was built, the land beside a stockpile cut into the ground was its
   --  pathway's own strip: walled under the footpath, the pathway run over the stone.  Now a stockpile to
   --  be made one level, put down whole, keeps a strip round it for its walls (Rim_M: one block column,
   --  a quarter metre, squarely; aslant one block along X and one along Y, 35 cm, the corners of blocks
   --  across a slanting line coming no nearer): its box lies that much further back from its front path's
   --  edge, and the three stretches of its pathway that much further out (squarely the sides' lines at
   --  U = -3/4 and its front and 3/4, the back's at its depth and 1 1/4; aslant two rows of corners
   --  further each).  Where the land of that strip stands more than Retain_Over_B over its floor it is
   --  its wall's: stone to its top, the top with it, and no path's to lay, whichever is laid first (a
   --  column of it trodden as a path's ground before its wall is wanted is made stone to its top when it
   --  is).  Where it does not, it is ground between a path and a zone, the path's to lay at its own row
   --  (Set_Path_Verge): the pathway reads that much wider there.  The fill side is as it was, its own
   --  edge column, stone from its top down.  The zone keeps it (Zone_View.Rim; saved, blob 75, a bit over
   --  its frame's blocks): its front's point is on its path's middle line as ever, and its box's frame
   --  begins the strip further in.  A path along which such a stockpile lies is another's to whatever is
   --  put down across it, as one it lies against is (Path_Is_Taken looks through the strip).
   --  Mine, said to him: the strip is kept round every such stockpile, on level ground too, so that its
   --  footprint is the same everywhere (twelve and a half metres across with its pathway, twelve before).
   --  Set_Pile_Rim (False), --no-pile-rim: put down against its paths, its walls under their footpath, as
   --  before.  Said when it is put down and kept with it; the switch itself is not saved.
   procedure Set_Pile_Rim (On : Boolean);
   function Pile_Rim return Boolean;
   --
   --  **Every retaining wall is stepped as the square's are, in a strip as wide as it has lifts, and the
   --  path fills what the wall leaves** (the afternoon of 2026-12-12; his answer to the call on the strip:
   --  "You can extend the pathway to fill the gap, and it can be more than 1.25m, don't forget the retaining
   --  wall is stepped like the sqaure, it is the rule for ALL retaining walls"; the rule set of that day,
   --  rules 3 and 4, docs/conventions/zones_meeting.md).  As it was built that morning a stockpile's wall
   --  stood in a strip one block column wide, sheer: the land of the strip clad in stone from its top down
   --  to the floor, however high (seven blocks, 1.75 m, east of the played square), and the edge of a floor
   --  held up over lower ground clad the same way.  Now:
   --    * **The strip is as wide as the wall has lifts**: one ring (Rim_M: a block column squarely, 35 cm
   --      aslant) for each Square_Lift_B (a metre) of bank, a ring at the least and Rim_Most_B at the
   --      most, the same on every side.  How many is forecast where the stockpile is put down, from the
   --      land as it lies: its level as its front's first half metre will give it, against the land in
   --      the ring just beyond the strip all round, a block allowed for what the path's laying moves
   --      (Rim_Slack_B).  Its box lies that much further from its front path's edge and its pathway that
   --      much further out.  The zone keeps it (Zone_View.Rim, Stepped; saved, blob 76).
   --    * **Each block column of the strip is planned by the square's rule of a strip's column**
   --      (Strip_Column in the body: one procedure, which the square's planner calls too): ring Kr out
   --      from the floor's edge of the rings kept, the floor at its row, **the ground beyond the strip
   --      straight out from it** at row R: a laid path's top, or the land's own where no path lies.
   --      The wall its bank wants stands in the rings nearest the floor, a ring a lift, counted up from
   --      the lower ground: against higher ground the lowest lift beside the floor and the top one,
   --      flush with the ground beyond, furthest out; holding the floor up, the top lift beside the
   --      floor, flush with it, and the lowest furthest out.  With fewer rings than lifts the outermost
   --      takes what is left.  A corner of the strip is what the side that asks more of it says.
   --    * **It waits for its path**: a column whose ground beyond is a path's column still to lay has
   --      nothing planned (the square's strips wait so: Set_Strip_Wait).
   --    * **The band builds it, as the square's walls are built**: the earth over a ledge dug off, then
   --      stone laid from its lowest row up (Column_Work, the square's own worker), a ring only once the
   --      ring nearer the floor has nothing more to do and the floor beside it is made: by whoever lays
   --      a stockpile's walls now, a stone a bout, the digging in the same bout.
   --    * **A column beyond the wall, and every column of the strip where no wall is wanted, is the
   --      path's to lay at the path's own row** (Set_Path_Verge), whatever its own ground's height: the
   --      pathway is that much wider there.  One with no path beyond it is left as the land lies.
   --    * The edge of a floor held up is no longer clad: the top lift stands in the strip beside it.
   --  Read from the ground each time; nothing of the plan is kept.  Asked of the zone: its floor's row,
   --  its frame and how many rings it keeps; never its kind.
   --  Set_Wall_Steps (False), --no-wall-steps: a stockpile put down keeps a strip of one ring and is walled
   --  sheer, as on the morning of 2026-12-12.  Said when it is put down and kept with it; the switch
   --  itself is not saved.
   --
   --  **The stable too** (2026-12-13; his answer of 2026-12-12: "Yes same with stable, the zone would move
   --  away from the path, but like the stockyard"): a stable built flat keeps the same strip, one to three
   --  rings (to four since that night, Set_Deep_Strips) as its banks will have lifts, its box that much further from its path, and its walls are stepped
   --  in it by the same plan and the same workers, once it stands.  It has no pathway round it (as the
   --  stockyard has none): beyond its wall the strip is its front path's to lay along its front, and is left
   --  as the land lies on its other sides.  Its walls were clad sheer on its own edge and in the land beside
   --  it, a path's own ground where a path ran there (a footpath over the stone).
   --  Set_Stable_Rim (False), --no-stable-rim: put down against its path and walled so, as before.  Said
   --  when it is put down and kept with it (the bits a stockpile's strip is saved by); not saved itself.
   procedure Set_Stable_Rim (On : Boolean);
   function Stable_Rim return Boolean;
   --  At placement only. A metre of solid bank to be faced in stone
   --  can close the pen in place of two timber rails and their posts.
   procedure Set_Pen_Banks (On : Boolean);
   function Pen_Banks return Boolean;
   --  **A strip is as wide as its wall has lifts, to four** (2026-12-13, night; rule 3 of the rule set: "for
   --  each 1m of retaining wall step inwards .25", John, 2026-11-20, with no most in it; the most of three
   --  rings was mine, and so is this of four).  The limit of three metres (Set_Pile_Fall) is of the fall across a stockpile's own
   --  ground; the land beside it can stand higher still.  Found with the front search (Set_Front_Search), which
   --  put down a stockpile at the awkward square at 1160 1090 whose bank asks four lifts of three rings: 16
   --  block columns of its wall steeper than a ring a lift, 7 sheer for more than a lift.  And the stockyard's
   --  banks, whose walls are the next to be stepped, ask four lifts or more on 32 block columns of the
   --  seventeen test stockyards (colony_run --sheer-stats).  With the rule the forecast goes on to a fourth
   --  ring where three are not enough; a strip that three rings hold is as it was.  **Tried at five first**:
   --  on his hillside with the limit of three metres off, where five lifts are asked, a strip of five rings
   --  had no stone sheer (34 block columns with three rings) and left earth showing on nine block columns
   --  beside the stockpile's ground and one side of it bare; with four, 13 sheer and no earth.  The ground
   --  between a path and a zone is the path's to lay as far as such a strip is wide (Verge_Reach), for that
   --  strip's block columns alone.  Saved with the zone in the two bytes its rings were saved in (the fourth
   --  ring by the bit of 32,768, which no frame had: a value's range widened, no blob's change).
   --  Set_Deep_Strips (False), --no-deep-strips: three rings at the most, as before.  Said when a zone is put
   --  down and kept with it; not saved itself.
   Rim_Most_B     : constant := 4;   --  the most rings a strip is kept (four lifts: four metres of bank)
   Rim_Most_Was_B : constant := 3;   --  (and before 2026-12-13, night: Set_Deep_Strips)
   procedure Set_Deep_Strips (On : Boolean);
   function Deep_Strips return Boolean;
   Rim_Slack_B : constant := 1;      --  blocks of bank allowed for in the forecast over what the land shows
   procedure Set_Wall_Steps (On : Boolean);
   function Wall_Steps return Boolean;
   --  Join corner stairs to the bank, finish the steps between paths,
   --  follow the nearest lip on diagonals and pack dips behind stone.
   --  A comparison rule for new work. Existing edits remain in saves.
   procedure Set_Wall_Joins (On : Boolean);
   function Wall_Joins return Boolean;
   --  **A hovel's walls are stepped** (2026-12-14; rule 3 of the rule set: "the retaining wall is stepped like
   --  the sqaure, it is the rule for ALL retaining walls", John, 2026-12-12).  A house's site walls itself on
   --  its own rim: a block column of stone from its floor to the top of the land beside it, however high
   --  (John, 2026-11-12: "dirt around the back of a blueprint is dug away and a retaining wall is built").  In
   --  the game as it is played 50 block columns of the hovels east of the square stood so for more than a
   --  lift, five blocks (colony_run --sheer-stats): 25 of their sides against the next hovel's site, 23
   --  against the housing zone's own land, 3 against a path.  With the rule a wall of more than a lift takes a
   --  second block column, as the square's takes a second ring, by the one rule of a strip's column
   --  (Strip_Column):
   --    * **against the zone's own land that is no house's site** (behind a hovel, beside the last of a row):
   --      the rim column is the first lift, a metre, and the land's column beside it holds the rest: it is
   --      brought to the height of the ground beyond it, stone from the first lift's top up.  Where the site
   --      is held up over lower land, the rim column is the last lift and the column beside it a ledge of
   --      stone a lift or less under the floor.
   --    * **between two hovels' sites more than a lift apart**: the first lift stands on the lower site's rim
   --      column and the rest is the higher site's rim column, whichever was begun first.  (Within a lift the
   --      wall is the earlier house's, as before.)
   --  Read from the world each time, as a site is: nothing of it is kept, and what is built reads as built.
   --  The land's column is taken while its own ground stands more than a lift over the floor or lies more
   --  than a lift under it, or is a ledge of laid stone with more than a lift between the floor and the ground
   --  beyond; its plan is made from the ground beyond it alone, which this wall never moves, so a wall built
   --  and planned again asks nothing more.
   --  Left as they were: a wall against a path (the column beyond it is the path's: "Don't run the pathway
   --  over the stone"), against land that is not the zone's own, beside a tree's foot, where another house's
   --  site lies beside the same column or the one beyond it, and what a wall wants over two lifts (the second
   --  column takes what is left, as a strip's last ring does).  A storehouse's site, the stockyard, is not
   --  stepped by this: its walls are the next piece.
   --  Set_Site_Steps (False), --no-site-steps: a site walled on its own rim however high, as before.  Not saved.
   Site_Rings_B : constant := 2;     --  the block columns a hovel's wall may take: its rim's and one of the land's
   procedure Set_Site_Steps (On : Boolean);
   function Site_Steps return Boolean;
   --  **A hovel's wall is stepped inward where the column beyond its rim is not its to take** (2026-12-14;
   --  the same rule 3, and John, 2026-11-20: "from lower ground for each 1m of retaining wall step inwards
   --  .25").  Set_Site_Steps left two walls as they were: one against a path, whose column beyond is the
   --  path's (John, 2026-12-11: "Don't run the pathway over the stone"; 2026-11-12: "the .25m next to the
   --  path will be reserved for a retaining wall"), and what a wall between two hovels wants over two lifts.
   --  With this rule their further lifts stand on the site's own yard, inward from its rim, a block column a
   --  lift, by the one rule of a strip's column (Strip_Column: the lift nearest the floor is the first ring):
   --    * where the land beyond is held back (a path above the yard), the rim column stands to the top and
   --      the columns in from it are ledges a lift apart, the lowest nearest the floor;
   --    * where the site is held up (a path or land below the yard, the lower of two hovels' sites), the rim
   --      column is the lowest lift, a lift over the ground beyond, and the columns in from it step up to
   --      the floor's edge.  Between two hovels the first lift stands on the lower site's rim, as before, and
   --      the others on the higher site's yard, counted from that lift's top.
   --  Only block columns of plain yard are taken: of the site, not of its door's way, and not under the house
   --  or its eaves as it stands or as it is drawn, so the one open column before its walls stays.  With one
   --  such column, the rim's (the yard beside and behind a hovel that reaches to no neighbour), the wall is
   --  as it was.  Site_In_Rings_B columns at the most; a wall of more lifts than its yard has columns has
   --  what is left in its rim column, as a strip's last ring has.  Where the land's column beyond the rim is
   --  the wall's to take (Set_Site_Steps) it is taken as before, and nothing stands inward.
   --  Read from the world each time: the ground beyond the rim, which this wall never moves, and the two
   --  houses' designs.
   --  Set_Site_Inward (False), --no-site-inward: those walls on the rim alone, as before.  Not saved.
   Site_In_Rings_B : constant := 4;  --  the block columns of its yard a hovel's wall may take, its rim's among them
   procedure Set_Site_Inward (On : Boolean);
   function Site_Inward return Boolean;
   --  Reserve a second lift at new, narrow street fronts where
   --  the next setback fits. A boxed-in lot keeps its first fit.
   procedure Set_Site_Setback (On : Boolean);
   function Site_Setback return Boolean;
   --  Leave up to one natural step above a pair of full lifts.
   procedure Set_Site_Crown (On : Boolean);
   function Site_Crown return Boolean;
   --  **A stockyard keeps a strip for its walls** (2026-12-14, evening; rule 3 of the rule set: "the retaining
   --  wall is stepped like the sqaure, it is the rule for ALL retaining walls", John, 2026-12-12; rule 1: no
   --  wall takes room from a zone's ground).  A stockyard's ground is its storehouse's site, all of it places:
   --  its banks were walled on its own rim, a block column of stone from its floor to the top of the land
   --  beside it however high, by its storehouse's builders.  At the ten test stockyards put down whole 718 of
   --  1,818 block columns topped with stone stood so for more than a lift, up to four metres (colony_run
   --  --sheer-stats).  With the rule a stockyard put down whole keeps the strip a stockpile and a stable keep
   --  (Set_Wall_Steps), as many rings as its banks will have lifts, to four, its box that much further from
   --  its path:
   --    * **its floor is its path's row still** (Floor_By_Path), read across the strip at the two ends of its
   --      front, and the strip's width is forecast from that floor (Rim_Forecast: by the land on its path's
   --      line as it lies);
   --    * **its walls stand in the strip**, stepped by the one rule of a strip's column (Strip_Column), and
   --      its own rim holds no wall where the strip does;
   --    * **its storehouse's builders make them** with the rest of its ground, of the stone carried to the
   --      storehouse (For_Site visits the strip's columns, Plan_Of answers for them by the strip's own plan,
   --      Rim_Plan_Of, from the storehouse's floor): nothing of a stockyard's strip is the band's, whose work
   --      on a zone's walls asks Zone_Floor and is given none for a stockyard;
   --    * **before its way in the strip is no wall's**: it lies at the path's row, the path's to lay (rule 2:
   --      "horses an carts need level access to paths and zones where they enter"), its flank stone where the
   --      wall beside it lies lower, that wall's end within a lift of it; the stair, where there is one, begins
   --      at the yard's edge as ever, and the yard's own column between the stair and the strip beside it is
   --      the wall's still (it was that side's wall and the stair's outer flank: a slot at the floor otherwise);
   --    * **it does not wait for its path**, as a stockpile's strip and the square's do: its plan reads the
   --      ground beyond it as that lies, and a wall built before a path is laid there is planned again by the
   --      path as laid (its builders can take down what they laid; a storehouse held up for a path nobody
   --      comes to lay would be a colony with none);
   --    * **it is kept whole until its storehouse is begun**: its floor is its storehouse's, read when that is
   --      begun (the colony's second morning at the soonest), and until then nothing of the strip has a plan:
   --      no path lays it and nothing is put on it;
   --    * it has no pathway round it: beyond its wall the strip is its front path's to lay along its front;
   --      on its other sides it is left as the land lies, but **a column of plain earth that stands more than
   --      a block off the row its plan has it at, or beside the yard's ground more than a block off the floor,
   --      is brought to that row by the builders** (the plan reads the ground beyond the strip; the strip's own
   --      land can stand higher than both).
   --  A block column that is of the storehouse's site by its design is the site's, whatever the strip's list
   --  has (laid out along a path at 45 degrees the two part by a column here and there).  **And a block column
   --  of the yard's own ground that the site's design does not reach**, which happens there too, is listed
   --  with the strip and made with it: level with the floor, and where the strip beside it holds land back,
   --  that wall's first ledge (left as the land lay it was a trench a block column wide between the yard and
   --  its wall; made level with the floor all along, a pocket at a corner that three builders starved in).
   --  **The strip's width is forecast from the ground under the front's nearest point**, a tree's crown over
   --  it or not (a stockyard held under a tree was forecast one ring for a bank of three lifts).  **A column
   --  whose land beyond is not found** within the depth a wall goes, ground the colony does not hold, is none
   --  of the strip's: its site's rim is walled there as with no strip.
   --  Left: a stair's own steps stand over the yard's floor beside the flight, on its inner side, as they did
   --  (nine block columns of two corner stairs at the ten: no bank's wall, and a ledge there would take the
   --  yard's floor).  One zoned between two corners (the scripts' way; the player's with Set_Yard_Box off)
   --  keeps no strip and is walled as before.
   --  Read from the ground each time; nothing of the plan is kept, and no blob changes (the strip's rings are
   --  saved with the zone in the bits a stockpile's and a stable's are).
   --  Set_Yard_Rim (False), --no-yard-rim: put down against its path and walled on its own rim, as before.
   --  Said when it is put down and kept with it; not saved itself.
   procedure Set_Yard_Rim (On : Boolean);
   function Yard_Rim return Boolean;
   --  **Nobody stands on the stepped walls of a stockyard laid out along a path at 45 degrees**
   --  (2026-12-14, with the rule above; Castle.Nav.Set_Shut).  The walking map's cells are half a metre
   --  square to the grid.  A step of more than two blocks that runs aslant has no floor along its foot, a
   --  cell there having one block column of the higher ground among three of the lower: so a flight of
   --  ledges a lift apart is walked down, cell by cell into the yard, only where each ledge is just two rows
   --  of block columns wide.  At a corner of the strip, and where the yard's own ground widens the first
   --  ledge by a row, a cell of a ledge lies a cell away from the next level down: it is dropped onto from
   --  the ledge above, a metre, and never left.  Of 767 stockyards built on the spot at the census's ten
   --  places 14 had such spots, 25 in all, every one aslant (colony_run --yard-pits; squarely a ledge is one
   --  block column wide and its cells run out where the bank does: none).
   --  With the rule, from when the storehouse is walked where it is drawn (its ground made, and its yard's
   --  walls with it: Walked_Drawn), a cell with three or more of its four block columns in the strip of a
   --  stockyard aslant that keeps two rings or more, or in its own ground that its site does not reach, has
   --  no floor: nobody walks over it, stands on it or drops onto it, and whoever is sent to a place on it is
   --  sent to the nearest floor.  The strip before the way in is left out.  Until the storehouse's ground is
   --  made the strip is walked as it lies, by the builders who make it.
   --  Set_Wall_Shut (False), --no-wall-shut: walked as its blocks lie.  Not saved.
   procedure Set_Wall_Shut (On : Boolean);
   function Wall_Shut return Boolean;
   --  (for the tools, colony_run --column: what block column (Bx, By) is to a stockyard's strip, in words;
   --  none of any: "")
   function Strip_Says (Bx, By : Integer) return String;
   --  (a measure, counted when asked: stockpile Z's strip, the block columns of nobody's ground beside its
   --  own, its corners with them, off every path's strip; of one put down without, the columns squarely
   --  beside its ground, its paths' own among them)
   type Rim_Count is record
      Columns : Natural := 0;       --  its block columns,
      Banked  : Natural := 0;       --  of them: the land more than Retain_Over_B over its floor (its wall's),
      Stone   : Natural := 0;       --  of those: stone to their top, the top with it,
      Path_Over : Natural := 0;     --  a path's footpath for their top (the pathway run over the stone),
      Rock    : Natural := 0;       --  rock, a boulder or ore with no earth in it (no wall is laid in rock),
      Earth   : Natural := 0;       --  or earth showing still;
      Trodden : Natural := 0;       --  of the rest: laid as a path's ground,
      Left    : Natural := 0;       --  or as the land lies
      Islands : Natural := 0;       --  (counted apart: nobody's block columns inside its own box, ground the
      Islands_Over : Natural := 0;  --  zoning left out; and those of them more than Retain_Over_B over its floor)
      --  (of one whose walls are stepped, Set_Wall_Steps: its strip's columns as its plan has them)
      Rings   : Natural := 0;       --  the rings it keeps
      Walls   : Natural := 0;       --  columns of its wall,
      Walls_Done : Natural := 0;    --  of them: with nothing more to dig or lay,
      Undone_X, Undone_Y : Integer := 0;     --  (the first of the others, and what it wants: its ground's top, the
      Undone_Top, Undone_Plan, Undone_Stone : Integer := 0;   --  top its plan has, its plan's lowest row of stone)
      Lifts   : Natural := 0;       --  the most lifts in its wall,
      Short   : Natural := 0;       --  columns that stand steeper than a ring a lift: more lifts than rings,
      Waits   : Natural := 0;       --  columns with nothing planned yet: their path still to lay,
      Beyond  : Natural := 0;       --  columns beyond the wall or where none is wanted: a path's to lay,
      Beyond_Laid : Natural := 0;   --  of them: laid as a path's ground (the path fills what the wall leaves),
      Beyond_Off  : Natural := 0;   --  (of those: at another row than the ground straight out beyond them,
      Beyond_Off_Most : Natural := 0;   --  the most rows one is off: that one's block column, the row it is
      Off_X, Off_Y, Off_Own, Off_Plan : Integer := 0;     --  laid at and the row of the ground beyond it),
      Beyond_Land : Natural := 0;   --  and those left as the land lies
      Beyond_Held : Natural := 0;   --  (of those: rock, a boulder, or earth with a trunk or a bush on it;
      Bare_X, Bare_Y : Integer := 0;                      --  the first of the others)
      Sheer   : Natural := 0;       --  **stone that stands sheer for more than a lift**: columns of its strip or
                                    --  its own edge, stone, more than Square_Lift_B over a column squarely beside
      Sheer_Most : Natural := 0;    --  (the most blocks one stands so,
      Sheer_X, Sheer_Y : Integer := 0;     --  and that one's block column)
      Trees   : Natural := 0;       --  (trees standing with a block column of their trunk on a column of its wall)
   end record;
   function Pile_Rim_Count (Z : Positive) return Rim_Count;
   Flat_Most_B : constant := 24;       --  (six metres: the deepest cut at the 58 was eighteen)
   --  Which reading gave a stockpile's level.
   type Flat_Reading is
     (Beside_Path,     --  (dragged) the middle of its ground's block columns beside a path
      All_Ground,      --  (dragged, or put down whole with none of its ground in its front's first half metre)
                       --  the middle of all its ground: none of it lies beside a path
      Front_Row,       --  (put down whole) the middle of its ground's first half metre from its front path
      Front_Path);     --  (put down whole) raised to its front path's highest row: about level, only holes filled
   type Flat_Note is record
      Zone      : Natural := 0;        --  the stockpile last made one level (0: none yet)
      Level_M   : Float := 0.0;        --  the height its things lie at
      By_Path   : Boolean := False;    --  taken from its ground beside a path (else: from all its ground)
      Reading   : Flat_Reading := All_Ground;   --  and how
      Columns   : Natural := 0;        --  the block columns of its ground,
      Left      : Natural := 0;        --  those of them left as they lie (for good, or until a tree or the cart is gone),
      Cut_Most  : Natural := 0;        --  the deepest cut and
      Fill_Most : Natural := 0;        --  the highest fill (blocks),
      Moved     : Natural := 0;        --  and the blocks cut off or put under in all
      Bushes    : Natural := 0;        --  bushes that stood on it, moved up or down with their ground
      Shut      : Natural := 0;        --  its places closed: a block column in them is never moved (rock, water)
      By_Band   : Boolean := False;    --  nothing of it was moved as it was put down: it is the band's to make
      To_Make   : Natural := 0;        --  (Set_Pile_Labour), so many block columns of it,
      To_Move   : Natural := 0;        --  and so many blocks to cut off or put under (Cut_Most and Fill_Most: to be)
   end record;
   --  What a block column of a stockpile's ground is to its level.
   type Flat_Column is
     (At_Level,        --  it lies at the level
      To_Move,         --  earth to cut off or to put under
      Trunk_On,        --  left until the tree on it is felled, stump and roots
      Cart_On,         --  left until the cart is gone from it
      No_Ground,       --  (left for good, from here on) no ground is found there
      Too_Far,         --  further off the level than Flat_Most_B
      Not_Earth,       --  its top is nothing of the land's: stone laid there, something built
      Water_In,        --  water in what would be moved
      Thing_Over,      --  something stands where the earth would go
      Water_By);       --  water stands beside it, higher than it would be cut to: its bank
   subtype Flat_Waits is Flat_Column range Trunk_On .. Cart_On;
   subtype Flat_Never is Flat_Column range No_Ground .. Water_By;
   --  An instrument's (`colony_run --column`, `--flat-scan`): what the block
   --  column is to the level of the stockpile whose ground it is (Zone 0:
   --  it is no stockpile's), read from the world as it lies now.
   procedure Flat_Column_At (Bx, By : Integer; Zone : out Natural; Level_M : out Float; Kind : out Flat_Column);
   function Last_Flat return Flat_Note;
   function Piles_Flattened return Natural;
   function Last_Flat_Said return String;     --  that note in a line, for a log ("made one level: ...", or, the
                                              --  band's to make, "to be made one level by the band: ...")
   --  (a measure, for the checks: how many times one walking a way was told to find it again because a
   --  stockpile's ground was made level under it, Settle_On; not saved)
   function Flat_Replans return Natural;
   --  What is on board and who is working at the cart. A hand turn
   --  keeps its handler while the horse is out and the shafts are down.
   type Cart_Task is
     (No_Task, Load_Cart, Unload_Cart, Fetch_Crock, Bring_Crock, Back_To_Team, Take_Crock, Meal_Break, Serve_Camp,
      Turn_There, Turn_At_End, Seek_Room,
      Unhitch, Lead_Round, Take_Shafts, Swing_By_Hand, Return_To_Horse, Hitch_Again);
   type Cart_Report is record
      Handler : Natural;
      Action  : Cart_Task;
      Goods   : Per_Kind;
      Stew    : Natural;  --  on the bed
      In_Hand : Natural;  --  points of stew with the handler
      Site    : Natural;  --  house currently receiving freight, zero at a yard
   end record;
   function Report_On_Cart (K : Positive) return Cart_Report;

   --  Workers may take a draft team from camp for a distant order
   --  until the stable or stockyard takes over. The comparison switch
   --  affects new trips only. Walking counts individual timber errands
   --  for construction, including the walk to the stack.
   procedure Set_Early_Hauls (On : Boolean);
   type Early_View is record
      Cart, Horse, Handler, Site, Pile, Leg, Phase : Natural := 0;
      Reserved, Held, Walking, Searches : Natural := 0;
      Berth : Vec3 := (0.0, 0.0, 0.0);
   end record;
   function Early_Haul return Early_View;

   --  One trip between hands and bed, including the time before
   --  ownership changes. Reading this view never reserves a load.
   type Rail_View is record
      Cart : Natural := 0;
      Kind : Item_Kind := Nothing;
      Count : Natural := 0;
      Stowing : Boolean := False;
      Progress : Float range 0.0 .. 1.0 := 0.0;
   end record;
   function At_Rail (I : Positive) return Rail_View;
   --  Total includes the quantity currently in hand at either end
   --  of the stroke. Use it to reconstruct a partly opened tie.
   type Pile_Transfer is record
      Place, Site, Slot : Natural := 0;  --  one stockpile place or one house
      Kind : Item_Kind := Nothing;
      Total, Amount : Natural := 0;
      Stowing : Boolean := False;
      Progress : Float range 0.0 .. 1.0 := 0.0;
   end record;
   function At_Loading_Pile (I : Positive) return Pile_Transfer;
   function Cart return Cart_View;
   function Cart_On (X, Y : Float) return Boolean;   --  (metres) its bed is over that ground (any cart's)
   function Cart_Here (X, Y : Float) return Natural; --  which cart's bed is over that ground (0: none)
   function Cart_Beside return Vec3;                 --  where one stands to take from it
   procedure Set_Cart_Salt (Lb : Natural);           --  (scripted starts and checks: what is left in it)
   --  For a tool that founds one colony after another in the same world (colony_run --square-scan):
   --  the cart's bed taken off the ground it stands on, before the colony is given up (Reset leaves
   --  the world as it is: the bed of the last colony's cart stood on in the next one's path, eight
   --  metres from where the last was founded, and that stretch of path was never laid).
   procedure Take_Cart_Away;
   function Deer_Salted return Natural;              --  deer butchered with salt for all their meat, all told
   function Deer_Unsalted return Natural;            --  and with less than that
   type Fresh_View is record
      Stored, Carried, Aboard : Natural := 0;   --  pounds, excluding salted meat
      Oldest_Tick : Natural := 0;                --  tick of butchery, zero if none
   end record;
   function Fresh_Meat return Fresh_View;
   function Meat_Lost return Natural;                --  pounds of meat not kept for want of salt, all told
   function Hit_Chance (Metres : Float) return Float;

   procedure Set_Spare_Deer (On : Boolean);   --  a protection: deer are not hunted (default off)
   function Spare_Deer return Boolean;

   type Carcass_View is record
      Centre : Vec3;          --  where it lies (or the carrier's feet)
      Turn   : Float;         --  the way its spine lies
      Class  : Castle.Deer.Class;
      Lying  : Boolean;       --  False: carried
      Holder : Natural;       --  carrying it, or 0
   end record;
   function Carcass_Count return Natural;           --  K in 1 .. Carcass_Count
   --  (a measure, not saved: how often a whole deer was laid down unbutchered, by why, and how many
   --  of those times on a stockpile's ground.  John, 2026-11-23: "a hunter placed the deer in the
   --  stockpile without quatering it, I have only seen it happen once, and I don't know what caused
   --  it".  No_Hunter_Now: its carrier was given another job; No_Room_For_It, No_Way_Home: nowhere
   --  to butcher it, or no way there, and its carrier hungry or night come; Its_Carrier_Died.)
   type Carcass_Drop is (No_Hunter_Now, No_Room_For_It, No_Way_Home, Its_Carrier_Died);
   function Carcasses_Dropped (Why : Carcass_Drop; In_A_Stockpile : Boolean := False) return Natural;
   --  **A deer is butchered by whoever carries it home.**  A hunter given
   --  another job with a deer on its shoulders put it down where it stood,
   --  whole, for any hunter to fetch: in the stockpile if that is where it
   --  stood, and for good if the band had no other hunter.  It brings the
   --  deer home and butchers it first now, then takes up its new job; only
   --  with nowhere to butcher it does it put it down, as before.
   --  Set_Kill_Home (False), --no-kill-home: put down at once, as before.
   --  Not saved.
   procedure Set_Kill_Home (On : Boolean);
   function Kill_Home return Boolean;
   function Carcass_Used (K : Positive) return Boolean;
   function Carcass_At (K : Positive) return Carcass_View;
   function Kills return Natural;                    --  deer brought down
   function Shots return Natural;                    --  arrows loosed

   type Arrow_View is record
      From, To : Vec3;        --  the bow and where it ends (a deer, or the ground past it)
      Flight   : Float;       --  0 .. 1 along the way; 1: it has landed
      Stuck    : Boolean;     --  missed: it lies in the ground at To
   end record;
   function Arrow_Count return Natural;
   function Arrow_At (K : Positive) return Arrow_View;

end Castle.Colony;
