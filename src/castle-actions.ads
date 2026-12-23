with Castle.Colony; use Castle.Colony;
with Castle.Hash;
with Castle.Math;   use Castle.Math;
with Castle.Text;

--  The action table: what an actor can do to the world by intent.  Each
--  action is a named row saying what it is done to and who may do it, and
--  every interface (the development panels, the game's context menus, the
--  command line) acts through Perform and nothing else: no interface has an
--  action of its own.
--
--  The player and the serfs are one kind of actor (Castle.Colony.Actor)
--  using this one set of actions; rank narrows what each may do.  Today the
--  player may do every one and a serf none: a row's Least is the lowest
--  rank that may, and comes down as roles arrive (a farmer directing his
--  hands).  A context menu is Menu_For: what this actor may do to that
--  thing, now.
--
--  What is not here: what the band does for itself (gathering, hunting,
--  cooking: its jobs' own work), and Castle.Colony.Supply, which conjures
--  goods for scripted starts and checks and is nobody's to do.
package Castle.Actions is

   type Action is
     (Raise_Stake,        --  the homestake, once
      Lay_Path,           --  a footpath from one point to another
      Zone_Stockpile,     --  a stockpile, corner to corner
      Zone_Camp,          --  the camp, its fire here
      Give_Job,           --  a person's job (its starting job, until hiring)
      Follow,             --  keep the eye on a person (the interface's own: nothing in the colony changes)
      Set_Reserve,        --  the surplus to keep of wood, straw, meat, vegetables, apples, food grain, fish, honey or wax
      Set_Winter_Store,   --  days of food held back for winter
      Spare_Apples,       --  a protection: apple trees are not felled
      Spare_Deer,         --  a protection: deer are not hunted
      Zone_Housing,       --  housing, corner to corner: where the band may build its homes
      Fill_Housing,       --  housing, all the ground inside a round of paths
      Place_Stockpile,    --  a stockpile put down whole with its path, held by its middle here and turned
                          --  (Castle.Colony.Place_Box); with Castle.Colony.Set_Box_Place off, the one
                          --  stockpile, Stockpile_Side_M square, beside a path here
      Zone_Stockyard,     --  the stockyard, corner to corner: where the storehouse is built, once
      Unzone_Housing,     --  ground taken out of the housing again, corner to corner; a hovel there is marked
      Mark_Hovel,         --  a hovel marked for razing, or the mark lifted
      Make_Builder,       --  a person set to building: a forester that takes a house before the others (for
                          --  development: Dev_Jobs)
      Pull_Housing,       --  housing pulled with its path: begun here, pulled to there, on the rows asked
                          --  (Castle.Colony.Pull_Housing)
      Place_Stockyard,    --  the stockyard put down whole with its path, twenty metres square, held by its
                          --  middle here and turned (Castle.Colony.Place_Box; with Castle.Colony.Set_Yard_Box
                          --  off the interface gives Zone_Stockyard, corner to corner, instead)
      Make_Stockman,      --  a person named the storehouse's stockman: a porter (Castle.Colony.Name_Stockman;
                          --  for development: Dev_Jobs)
      Make_Carpenter,     --  and its carpenter: a forester (Castle.Colony.Name_Carpenter; for development)
      Remove_Stockpile,   --  a stockpile removed, once what lies on it is carried off; or the order taken back
                          --  (Castle.Colony.Remove_Stockpile; never the stockyard)
      Place_Stable,       --  the stable put down whole with its path (its yard, its building, its pen), ten metres
                          --  along its path and twelve and a half back, held by its middle here and turned
                          --  (Castle.Colony.Place_Box), once
      Remove_Path,        --  the path here taken away, as far along its line each way as no zone lies along it
                          --  (Castle.Colony.Remove_Path; never the square's own)
      Make_Stockhand,     --  a person named a stockhand of the storehouse's: a porter (Castle.Colony.Name_Stockhand;
                          --  for development: Dev_Jobs)
      Lay_Road,           --  a road from one point to another: two paths side by side, two metres across
                          --  (Castle.Colony.Lay_Road; John, 2026-12-09)
      Designate_Stockpile,   --  a stockpile designated for a purpose, a lumber yard, or made a stockpile like any
                          --  other again (Castle.Colony.Designate_Stockpile; John, 2026-12-09: "The player can
                          --  designate as a lumber yard")
      Designate_Craft,    --  a housing area set aside for workshop homes, or returned to housing
      More_Strips,        --  survey three more strips at an existing farm
      Keep_Bees,          --  order or lift a bench at an existing orchard
      Raise_Granary,      --  a granary ordered at a farmstead, or ordered down (Castle.Colony.Order_Granary)
      Stock_Furniture,    --  keep one spare of each household fitting
      Set_Strip_Length,   --  change the length allowed for new surveys at one farm
      Mark_Fishing,       --  permit the exact cast or withdraw the mark on a bank
      Order_Fisher_Hut,   --  reserve a lake lot or withdraw its unstarted order
      Ask_For_Counsel,    --  ask the priest to visit a household or repeat his report
      Staff_Lake_Hut);    --  release the fisher or reopen the post

   --  What an action is done to.  The reserves belong to the stockpiles
   --  (every stockpile stands for the colony's stores until zones have
   --  their own); the protections to the colony.
   type Target_Kind is (The_Ground, A_Person, A_Stockpile, The_Camp, A_Deer, The_Colony);

   type Rank is (Nobody, Serf, Leader);
   function Rank_Of (Who : Actor) return Rank;

   type Row is record
      Name  : Castle.Text.Line;     --  as a menu or a log names it
      On    : Target_Kind;
      Least : Rank;                 --  the lowest rank that may do it
   end record;
   function Row_Of (A : Action) return Row;
   function Name (A : Action) return String;
   function May (Who : Actor; A : Action) return Boolean;
   function Strip_Limit_M (Allow_Long : Boolean) return Positive;

   ------------------------------------------------------------------ orders

   type Order (What : Action := Follow) is record
      By : Actor := The_Player;
      case What is
         when Raise_Stake =>
            Stake_At  : Vec3 := (0.0, 0.0, 0.0);     --  a point on the ground (metres)
            As_Square : Boolean := False;            --  the homestake and the campfire one: a square of
                                                     --  Castle.Colony.Square_Side_M with its path round it, its
                                                     --  middle there (Castle.Colony.Place_Square); False: the
                                                     --  stake's post, the camp to be zoned apart
            Stake_Way : Castle.Colony.Way_Index := 0;   --  (As_Square: the way it is turned)
         when Lay_Path | Lay_Road =>
            From, To : Vec3 := (0.0, 0.0, 0.0);
         when Zone_Stockpile | Zone_Housing | Zone_Stockyard | Unzone_Housing =>
            X0, Y0, X1, Y1 : Float := 0.0;           --  corners, in either order
         when Mark_Hovel =>
            Hovel  : Natural := 0;                   --  the house
            Marked : Boolean := True;
         when Remove_Stockpile =>
            Pile   : Natural := 0;                   --  its zone
            Remove : Boolean := True;                --  False: the order taken back
         when Designate_Craft =>
            District : Natural := 0;
            Crafts   : Boolean := True;
         when More_Strips =>
            Farm : Natural := 0;
            Survey_Limit : Natural := 0;    --  the total shown to the player when the order was made
         when Set_Strip_Length =>
            Strip_Farm : Natural := 0;
            Allow_Long : Boolean := False;
         when Keep_Bees =>
            Grove : Natural := 0;
            Install : Boolean := True;
         when Raise_Granary =>
            Grain_Farm : Natural := 0;
            Raise_It   : Boolean := True;            --  False: it is to come down (or, not begun, is not to be raised)
         when Staff_Lake_Hut =>
            Lake_Lot : Natural := 0;
            Lake_At : Vec3 := (0.0, 0.0, 0.0);
            Pause_Lake : Boolean := False;
         when Order_Fisher_Hut =>
            Hut_At : Vec3 := (0.0, 0.0, 0.0);
            Hut_Way : Castle.Colony.Way_Index := 0;
            Cancel_Hut : Natural := 0;
         when Mark_Fishing =>
            Bank_At : Vec3 := (0.0, 0.0, 0.0);
            Cancel_Bank : Natural := 0;   --  0 for a new mark, otherwise the expected ground
         when Designate_Stockpile =>
            Yard    : Natural := 0;                  --  its zone
            As_What : Castle.Colony.Pile_Purpose := Castle.Colony.Lumber_Yard;   --  (No_Purpose: one like any other again)
         when Zone_Camp =>
            Fire_At : Vec3 := (0.0, 0.0, 0.0);
         when Remove_Path =>
            Path_At : Vec3 := (0.0, 0.0, 0.0);       --  a point of its ground
         when Place_Stockpile | Place_Stockyard | Place_Stable =>
            Pile_At  : Vec3 := (0.0, 0.0, 0.0);
            Pile_Way : Castle.Colony.Way_Index := 0;   --  the way it is turned (its path's, the box on the left)
         when Fill_Housing =>
            Inside : Vec3 := (0.0, 0.0, 0.0);        --  a point of the ground to be filled
         when Pull_Housing =>
            Begun, Pulled_To : Vec3 := (0.0, 0.0, 0.0);      --  where it was begun and where it was pulled to
            Rows : Castle.Colony.Pull_Rows := Castle.Colony.Side_Begun;   --  the side it was begun on, the other, both
         when Give_Job | Follow | Ask_For_Counsel | Make_Builder | Make_Stockman | Make_Carpenter | Make_Stockhand =>
            Whom : Natural := 0;                     --  the member (Follow 0: nobody any more)
            Job  : Job_Kind := Unassigned;           --  Give_Job
         when Set_Reserve =>
            Kind   : Item_Kind := Nothing;
            Amount : Natural := 0;
         when Set_Winter_Store =>
            Days : Natural := 0;
         when Spare_Apples | Spare_Deer | Stock_Furniture =>
            On : Boolean := True;
      end case;
   end record;

   type Refusal is
     (None,
      Not_Permitted,        --  this actor may not do it
      No_Such_Target,       --  nobody, or nothing, of that kind to do it to
      Not_Now,              --  the colony is not ready for it (no stake yet; a stake already)
      The_Ground_Refused);  --  the world would not have it there (Why_Not says why)
   type Result is record
      Done  : Boolean := False;
      Count : Natural := 0;         --  blocks of path laid, cells zoned, hovels a housing zone has room for,
                                    --  block columns taken out of the housing, metres of path taken away,
                                    --  survey count (More_Strips) or length in metres (Set_Strip_Length)
      Marked : Natural := 0;        --  hovels marked for razing, or fishing ground ID
      Why   : Refusal := None;
      --  Lay_Path: the end the line was laid to, and what stopped it short of the end asked
      --  (Path_Cut; Not_Stopped: nothing did)
      Reached : Vec3 := (0.0, 0.0, 0.0);
      Stopped : Castle.Colony.Path_Stop := Castle.Colony.Not_Stopped;
   end record;

   --  The player's housing is pulled with its path (John, 2026-11-20: "it
   --  will include the path with the zone placement"): the Housing tool and
   --  the ground's menu give a Pull_Housing order.  Off (--no-housing-pull):
   --  a Zone_Housing order, beside a path that is there, as before.  What
   --  an order does is the order's own: this is only which the interface
   --  makes.  Not saved.
   Housing_Pull : Boolean := True;

   Path_Snap : Boolean := True;
   --  A path is ordered straight or at 45 degrees, its ends on corners of
   --  blocks (John, 2026-11-19: "I think we need to lock the paths to
   --  straight and 45 degree angles, slighty being off doesn't really work
   --  in a voxel world"; Castle.Colony.Path_Line_Start): Perform lays a
   --  Lay_Path order along Path_Begin (From) .. Path_Reach (that, To), and
   --  whoever shows a line before it is ordered shows it by the same two,
   --  so the line shown is the line laid.  Off (--no-path-snap): the line
   --  as it is given, as it was.  Not saved: it is how an order is read.
   function Path_Begin (P : Vec3) return Vec3;
   function Path_Reach (From, P : Vec3) return Vec3;

   Path_Cut : Boolean := True;
   --  A pull of the path tool is stopped where a path cannot be laid (John,
   --  2026-11-27: "as well as preventing the player from pulling paths path
   --  terrain too steap that it wont draw on"): Path_Reach gives the
   --  furthest end short of where it is pointed that the line can be laid to
   --  (Castle.Colony.Path_Line_Reach: before the first metre with nothing
   --  that will be laid, before a zone, a hovel's lot or the cart), and
   --  Path_Pulled that end with the end asked and what stops it.  Perform
   --  lays the line to that end and says in its result where it reached and
   --  what stopped it; a pull none of which can be laid is refused with the
   --  reason (Why_Not).  Given its own end Path_Reach gives that end, so
   --  the line shown, the line ordered and a line gone on from are one.
   --  It is a snapped line's: with Path_Snap off a line is as it is given,
   --  not cut.  Off (--no-path-cut): the line ordered whole, as it was.
   --  Not saved: it is how an order is read.
   function Path_Pulled (From, P : Vec3) return Castle.Colony.Line_Reach;
   function Path_Stopped_Said (Pull : Castle.Colony.Line_Reach) return String;
   --  "the path stops here: bare rock ahead: a path is laid on earth" of a
   --  pull stopped short, "no path there: bare rock here ..." of one none of
   --  which can be laid; "" of one laid whole.

   Path_Marks : Boolean := True;
   --  What of a path's line will not be laid is shown and said before it is
   --  ordered (John, 2026-11-27: "as well as preventing the player from
   --  pulling paths path terrain too steap that it wont draw on"): while the
   --  path tool's line is pulled, the block columns of it that stop a path
   --  (bare rock, a boulder or a trunk, ground out of its stretch's window:
   --  Castle.Colony.Path_Stops) are drawn in the colour of a thing refused,
   --  with Path_Said by the pointer, and in the note when the line is
   --  ordered.  False (the game's --no-path-marks): the line drawn as far as
   --  it will be laid and nothing said, as before.  It is what the
   --  interface shows: no order and nothing of the colony moves by it.
   function Path_Said (From, To : Vec3) return String;

   --  A road is ordered as a path is, by its middle line (John, 2026-12-09: "a road that's 2 meters wide
   --  to connect the square to faraway stockpiles"; Castle.Colony.Lay_Road): Perform lays a Lay_Road
   --  order along Road_Begin (From) .. Road_Pulled (that, To).To.  Road_Begin: Path_Begin, but that begun
   --  at a road's end it is the end of that road's middle line.  Road_Pulled: the middle line as the
   --  path tool would draw it, cut (Path_Cut) at the end both its lanes can be laid to, with what stops
   --  the lane that stops first.  Road_Said: Path_Said of whichever lane has the more that will not be
   --  laid.  (Toward: the point pulled to, as it was pointed: Castle.Colony.Road_Lanes.)
   function Road_Begin (P : Vec3) return Vec3;
   function Road_Pulled (From, P : Vec3) return Castle.Colony.Line_Reach;
   function Road_Said (From, To, Toward : Vec3) return String;
   --  "14 of 44 m will not be laid: bare rock" of the line From .. To as it
   --  would be ordered (Castle.Colony.Path_Line_Survey); "" when every
   --  metre of it will have something laid.

   Designate : Boolean := True;
   --  The colony's tools are a tree under one button, Designate, which puts
   --  the player into the zoning state (John, 2026-11-28: "we need to add a
   --  'designate' button tree for zones. That enters the player into a
   --  zoning state where they can see the current zone areas already placed,
   --  etc, see what they can zone, and a zone/path removal tool"; and, of
   --  what is seen, "see what zones types are availible for zoning, they can
   --  also see the outlines on the ground for current zones, but they can't
   --  see the outlines when they are not in").  In it: a button for each
   --  kind that can be zoned now, a line for each that cannot and why, and
   --  Remove; the game draws the zones' ground, the planned paths and the
   --  houses begun only while it is on (Castle.HUD.Tool_State.Designating).  Taking a
   --  colony tool up by any other way (the ground's menu, a script) enters
   --  it; Dig, Place, the button again or Esc with nothing in hand leave it.
   --  False (the game's --no-designate): the tools in a row and the zones
   --  drawn always, as before.  It is what the interface shows: no order and
   --  nothing of the colony moves by it.

   Square_Stake : Boolean := True;
   --  The homestake the player raises is the square (John, 2026-11-20:
   --  "Let's merge the homestake and the campfire, no physical stake now"):
   --  the ground's menu and the Homestake tool give Raise_Stake orders with
   --  As_Square.  False (--no-square): the post, and the camp zoned apart, as
   --  before.  An order says which itself (the scripts' --stake is the post,
   --  --square the square), so this is only what the player's own are.  Not
   --  saved: it is how the player's order is made.

   Dev_Jobs : Boolean := True;
   --  The jobs a serf comes to by itself are on a person's menu too, for
   --  development (John, 2026-11-19: "We can assign jobs in the development
   --  ... so keep adding new jobs as we work them in to that list, but the
   --  player won't need to delegate further, past opening positions"):
   --  Builder, and since 2026-11-22 Cook, Stockman and Carpenter (his word
   --  that day: "The cook is earned by skill, but the development UI is the
   --  backend we can assign jobs however we want with the development UI,
   --  the player won't be able to", and "yes add the cook and the stockman
   --  and carpenter").  Cook keeps its row among the jobs; Builder, Stockman
   --  and Carpenter follow them.  False (the game's --no-dev-jobs): the
   --  opening jobs alone (no job, gatherer, forester, hunter, porter), as
   --  the player is to have it: no Cook either.  An order to give the cook's
   --  job is carried out whichever way this is (the scripts' --cooks).

   procedure Perform (O : Order; R : out Result);
   function Why_Not (O : Order; R : Result) return String;   --  "" if it was done

   procedure Set_Arrivals (Band : Positive; Seed : Castle.Hash.U64; With_Households : Boolean := False);
   --  Who comes when the stake is raised: how many, and the seed they are
   --  made from.  The world's to say, not the actor's (the game and the
   --  runner set it from the command line and the world's seed).

   ------------------------------------------------------------------ what one may do to a thing

   type Target is record
      Kind  : Target_Kind := The_Ground;
      Index : Natural := 0;                    --  the member, the zone, the deer
      Point : Vec3 := (0.0, 0.0, 0.0);         --  where on the ground
   end record;

   Reserve_Step : constant := 10;              --  a reserve goes up and down by this

   type Step_Kind is (Single, Fewer, More);
   --  Fewer is always followed by its More: together one line of a menu, a
   --  step down and a step up of the same number.
   type Choice is record
      Label     : Castle.Text.Line;
      Todo      : Order;
      Two_Point : Boolean := False;   --  Todo holds the first point: the interface asks for the other
                                      --  (a path's far end, a stockpile's far corner) before it performs it
      Is_Now    : Boolean := False;   --  how things already stand (a person's present job)
      Step      : Step_Kind := Single;
   end record;
   Max_Choices : constant := 32;
   --  A stockpile can show up to 31 choices. Two for each of the nine
   --  goods with a reserve and two for the winter store, then the eleven orders about furniture and the pile.
   type Choice_List is array (1 .. Max_Choices) of Choice;
   type Menu is record
      Title : Castle.Text.Line;
      N     : Natural := 0;
      Items : Choice_List;
   end record;

   function Menu_For (Who : Actor; T : Target) return Menu;
   --  What Who may do to T as things stand, from the table: nothing (N = 0)
   --  where there is nothing, or nothing permitted.

   function Job_Name (J : Job_Kind) return String;   --  "gatherer"; "no job" for Unassigned
   --  (The code's own name: what a script's --job and the runner's logs say.  It does not move.)

   Document_Names : Boolean := True;
   --  The names a player reads are the design document's (stage 7, 2026-12-08).  The document's own
   --  note of what it changed: "Forester (wood gatherer) renamed Woodcutter.  Forester is now a noble";
   --  its "plain" is "the intuitive label used in tooltips and the serf menu".  So a job's and a
   --  trade's name on a person's sheet, in the band's list and on the menu is the plain name of its
   --  row (Castle.Rows, Castle.Design): the forester reads "Woodcutter", the stockhand "Stock Hand";
   --  the builder is the document's Wright, whose plain name is "Builder", as before.  False
   --  (--no-document-names): the names of before.  Not saved: it is what is shown.

   function Job_Shown (J : Job_Kind) return String;       --  "Woodcutter"; "No job" for Unassigned
   function Trade_Shown (T : Trade_Kind) return String;   --  "Builder", "Stock Hand"; "" for No_Trade
   function Thing_Shown (K : Item_Kind) return String;    --  "Rock": its row's name; "Stone" with the rule off
   function Pile_Shown (Purpose : Pile_Purpose) return String;
   function Thing_Word (K : Item_Kind) return String;     --  "rock": after a number or in a sentence
   function Jobs_Shown (J : Job_Kind) return String;      --  "woodcutters": the many of them, in a sentence

   Document_Things : Boolean := True;
   --  A thing's name on a sheet or a menu is its row's of the design document (stage 7, 2026-12-09;
   --  Thing_Shown, Thing_Word): "Rock" for stone, "Fruit" for apples, "Dirt" for earth, "Hide" for hides;
   --  the others read as they did, and a thing with no row (a ladder) keeps the code's name.  The
   --  document's, which are also those of John's first lists, taken as the default: told to him, his to
   --  change, and a switch of its own so that he can strike these and keep the jobs' names.  False (the
   --  option --no-document-things): the names of before.  Not saved: it is what is shown; the logs, the
   --  options and the colony's own sentences keep the code's names either way.

   Document_Skills : Boolean := True;
   --  A skill reads as the design document has it (stage 7, 2026-12-08; the specification's line 9: the
   --  document's, taken as the default, told to John that day, who said "go on"): its name from its row
   --  ("Woodcraft" for forestry, "Hauling" for portering, "Leatherwork" for tanning, "Husbandry" for
   --  taming), its level on the document's scale of 0 to 20, and the rank that level is (novice 0 to 4,
   --  apprentice 5 to 9, journeyman 10 to 14, master 15 to 20).  The level shown is twenty times the
   --  share of mastery the colony keeps, rounded down (a first value of mine): nothing the colony keeps
   --  or does with a skill moves, so no work's pace does.  The seven skills of the document that no
   --  work of the build uses yet (mining, smithing, weaving, pottery, healing, arms, letters) are not
   --  shown: nobody has a level in them until their trades come.  False (--no-document-skills): the
   --  eleven by the code's names, as a percentage.  Not saved: it is what is shown.

   function Skill_Shown (K : Skill_Kind) return String;   --  "Woodcraft" ("Forestry")
   function Skill_Word (K : Skill_Kind) return String;    --  "woodcraft": in a sentence
   function Level_Number (Share : Float) return String;   --  "7" ("36"): for a column
   function Level_Shown (Share : Float) return String;    --  "7" ("36 %")
   function Rank_Shown (Share : Float) return String;     --  "apprentice" (""): the rank that level is

end Castle.Actions;
