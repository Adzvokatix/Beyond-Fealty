with Castle.Hash;   use Castle.Hash;
with Castle.Math;   use Castle.Math;
with Castle.Bodies; use Castle.Bodies;
with Castle.Poses;
with Castle.Deer;
with Castle.Construction;
with Castle.Equipment;
with Castle.Fish_Stock;
with Castle.Pallets;
with Castle.Props;
with Castle.Wrights;

--  The serfs on screen and how they move.  For now a lineup to look at and
--  walkers on scripted routes; the colony's simulation will later own where
--  serfs are and what they do, and this layer will only show it.
--
--  Movement is presentation: each frame a serf's body follows where it is
--  meant to be through second-order filters (Castle.Second_Order), and a
--  stepper puts its feet down on the tops of real blocks: a foot stays
--  planted until its turn, then swings on an arc to a spot ahead (lifted
--  higher when stepping up a block), as .kkrieger's walk operator did,
--  adapted for two legs.  The pelvis rides on the feet with a bob and a
--  sway over the standing foot, the arms swing against the legs and lag a
--  little, the head looks into turns.  Each serf's filters take their
--  character from the genome: children quick and bouncy, elders slow and
--  heavily damped.
package Castle.Serfs is

   Max_Serfs : constant := 256;

   --  The tool of a job (John, 2026-11-11: "is there a way to place the bow
   --  on the back, and the axe on the hip when they aren't swinging it"): a
   --  forester's axe hangs behind the hip of its dominant side and is in
   --  its hands while it chops; a hunter's bow is across its back and in
   --  its off hand while it stalks and shoots (with a deer across its
   --  shoulders the bow is let down level across the small of its back).
   --  They are Castle.Props.Axe and Put_Bow, placed from the body's frames;
   --  between the two places a tool goes through a filter, not at once.
   --  Children carry none.
   Axe_Hold_S : constant := 0.8;   --  the axe stays in the hand this long after the last stroke
   Bow_Hold_S : constant := 2.5;   --  and the bow this long after a stalk or a shot
   Cloak_Px   : constant := 1.2;   --  a tool stowed on the back sits this much further out over a winter cloak
   Quiver_Tilt : constant := 0.6;  --  the hunter's quiver leans this far from upright (radians), its mouth to the drawing side
   Quiver_Sat  : constant := 1.35; --  and this far when he sits: along the belt, clear of the seat

   procedure Spawn_Lineup (N : Positive; Centre : Vec3; Facing : Float; Seed : U64; Winter : Boolean;
                           Each_Turned : Float := 0.0);
   --  N generated serfs in a row across Centre (a ground point), facing
   --  Facing, every job and age in turn; seen from in front, the first is
   --  on the left (in the order Describe lists them).  Each_Turned: each of
   --  them turned that far where it stands, the row lying as it did (a row
   --  seen from its side or from behind with nobody behind another).

   Walker_Round_M : constant := 64.0;
   --  A walker's way (and a walking deer's, Castle.Animals) is looked for
   --  on the ground within this of the circle on its two ends: with the
   --  whole map held, an end that cannot be got to would otherwise be looked
   --  for over all of it.
   procedure Spawn_Walker (From, To : Vec3; Seed : U64; Job : Job_Kind; Winter : Boolean;
                           Speed : Float := 1.3);
   --  A serf walking From to To and back, pausing at each end, by routes
   --  planned on the map (Castle.Nav): round what is in the way, at the pace
   --  the ground allows, planned again when an edit cuts the way.  Speed:
   --  its pace on grass (the map's times are scaled by Speed / Walk_Speed).

   procedure Plan_Walkers;
   --  Plan now for walkers that have no route (spawned this frame).
   function Route_Summary (I : Positive) return String;

   procedure Submit_Routes;
   --  The way each walker means to go, as strips over the ground
   --  (Castle.Marks): red when blocked or the goal can't be reached.

   --  Serfs the colony moves (Castle.Colony): each frame the game says where
   --  one is meant to be and what it is doing; the body follows as any serf
   --  does, and works: picking, it crouches a little, leans in and reaches
   --  into the bush with both hands in turn; putting down, it bends to the
   --  ground; chopping, it swings the axe two-handed from over its dominant
   --  shoulder into the trunk at Spot.  The work pose comes and goes through
   --  a filter, not at once.  A serf with a log on its shoulder carries it
   --  on the off side, steadied with the off hand.
   type Motion_Kind is (Stand, Walk, Pick, Put_Down, Chop, Sneak, Aim, Eat, Lie, Stir, Sit_Eat, Sleep, Dig);
   --  Sneak: walking crouched and leaning in (a hunter stalking); Aim: the
   --  bow held out toward Spot, the string drawn back to the cheek; Eat:
   --  food held at the chest in the off hand, the other hand going between
   --  it and the mouth; Lie: lying on its back, its feet toward Spot (it lies
   --  down and gets up through a filter, tipping back about its heels: the
   --  dead lie so); Sleep: asleep, lying on its side a little curled up,
   --  its feet toward Spot (it rolls onto its side as it goes down; which
   --  side is its own: John, 2026-11-12, "have serfs sleep on their side"); Stir: facing the pot at Spot, the dominant hand going round in
   --  it, the other at its rim; Sit_Eat: eating, sitting on a seat 35 cm
   --  high at Where, facing Spot, the feet out in front; Dig: a shovel in both
   --  hands, its blade driven into the ground at Spot, levered, lifted and
   --  thrown to the side (see Shovels).

   Shovels : Boolean := True;
   --  Dig_Phase follows the colony's progress through each stroke.
   --  The preview lineup uses Dig_Period. Shovels off (--no-shovel)
   --  shows the empty-handed reach also used for a child.
   Dig_Held : Boolean := True;
   --  The off hand grips the crossbar and the dominant hand slides
   --  along the haft. The loaded blade tips out to the dominant side.
   --  False (--no-dig-held) keeps the early free-running animation.
   Dig_Apart_Least : constant := 0.20;   --  m between the hands on the haft, at the least
   Dig_Aside       : constant := 0.22;   --  m: the edge toward the dominant side of the spot, so that the haft
                                         --  lies across the body, a hand on each side of it
   function Shovel_Held (I : Positive; F : Castle.Poses.Frames) return Castle.Poses.Frame;
   --  Origin on the iron edge. X runs along the cross grip, Z up the shaft.
   --  After Drive. Dig at the heap (Loaded false) or the field (true)
   --  for Phase 0 .. 1. Between them walk with the full blade at -1.
   --  Heap marks the trip to the rail instead. Lift from the boards
   --  (Muck_Stall), or recover a dropped clump at Spot, and cast onto
   --  the crown of the heap (Spot, including its height) by phase 1.
   Muck_Taken : constant := 0.28;  --  the loose clump now rides the blade
   procedure Dress_Field (I : Positive; Phase : Float; Loaded : Boolean; Heap : Boolean := False);
   Dig_Period    : constant := 2.2;    --  s
   Dig_Turn      : constant := 0.5;    --  rad: the trunk turned toward the throw
   Dig_Low       : constant := 0.55;   --  m up the haft from the edge to the dominant hand
                                       --  (the off hand at the crutch, Castle.Props.Shovel_Grip_M)
   Dig_Reach     : constant := 0.55;   --  m before the feet at the least,
   Dig_Reach_Most : constant := 0.85;  --  and at the most (a patch worked from beside it can lie further)
   Dig_Rise      : constant := 0.4;    --  m: the blade's ground no higher or lower than this from the feet's
   Shovel_Hold_S : constant := 0.8;
   function Spawn_Driven (G : Genome; O : Outfit; Where : Vec3; Facing : Float) return Natural;
   --  0: no room for another.

   type Solid_Reader is access function (Bx, By, Bz : Integer) return Boolean;
   procedure Set_Ground_Source (Solid : Solid_Reader);
   --  For the checks: what Ground_At takes for solid ground (null: the
   --  game's blocks, Castle.World_Blocks, as ever).  The feet of serfs and
   --  the hooves of deer are put down by it.

   Rest_Arms : Boolean := True;
   --  On the reference body, standing at rest: the upper arms Rest_Spread further out from the sides, the
   --  forearms Rest_Fore_In back in toward the body from them, so that the elbows stand out of the line
   --  of the arm, and bent Rest_Elbow more (John, 2026-11-24: "elbows angled away from the body at a
   --  resting state, slight bend at the arms"); gone as it walks (by 0.6 m/s) and as it works.  First
   --  values.  False (the game's --no-rest-arms): the arms at rest as they were.
   Rest_Spread  : constant := 0.18;   --  rad
   Rest_Fore_In : constant := 0.30;
   Rest_Elbow   : constant := 0.17;

   Kept_On_Ground : Boolean := True;
   --  The figure of one the colony drives is drawn on the ground of the place the colony has it in (2026-12-12;
   --  John, of those counted at a stockpile's cut with nothing under them: "Serfs in the air is a fault").  A place
   --  of the walking map is four block columns and has a floor where two of them stand on ground: the other two may
   --  be a hole of any depth, stepped over.  The figure stands on the ground of its own block column (Ground_At),
   --  so one whose place steps over a hole was drawn down in it whenever its own column was the hole's: at the foot
   --  of a stockpile's wall while the colony had it on the wall's top, two and a half metres down at one stockpile,
   --  where it could not find the way back up (it looks a metre and a quarter up for its ground) and went on at
   --  that level, inside the bank.  With this: where the colony's place for it is over a column with no ground in
   --  the three rows under its feet, the figure is led to the nearest of the eight columns round that one that
   --  bears at that height (Kept_Inset from that column's edge, so that both feet stand on it; along the edge it
   --  goes on as the colony does); and neither it nor a foot of it goes down more than a step to a column's ground
   --  that lies more than a step under where the colony has it (the root's filter rounds a corner, and a foot
   --  lands before the hip).  Not of one on a ladder, lying, asleep or sitting.  False (the game's
   --  --no-kept-on-ground; Set_As_It_Was): on its own column's ground, as before.  Drawing only: the colony's
   --  place for it is the colony's (Castle.Colony.Set_Feet_Down stands one who has stopped on ground there).
   Kept_Inset : constant := 0.10;      --  m
   procedure Set_As_It_Was (On : Boolean);
   --  On: every switch of the round of 2026-11-24 (the animations gone over) off, so that the
   --  poses are main's of that morning to the bit (serf_check, "the poses as they were", holds
   --  it); off: each back at its default.  A new switch of a pose goes into its body.

   Clear_Of_Head : Boolean := True;
   --  At work, on the reference body, the hands kept out of the head (John, 2026-11-24: "eating,
   --  shooting, carrying deer, all the animations we need to double check".  The poses were made for
   --  a head of six pixels; the reference body's is seven or eight, a voxel of hair over it, and it
   --  tips forward at work: a hand or a forearm of every serf went into its head as it ate, aimed and
   --  chopped, serf_check's "hands at work").  Eating, the hand comes up to before the mouth, placed in
   --  the head's own frame as the head is tipped (Mouth_Clear, Mouth_Drop); aiming, the string is drawn
   --  to beside the face, the chest turned all but side on so that the bow's shoulder leads (Aim_Turn),
   --  the bow arm out from it toward the mark (Bow_Reach), the trunk upright (Upright) and the head
   --  turned back to the mark and looking at it, not at its feet; chopping, the axe is swung from out
   --  behind the dominant side at the chest's height, below the chin (Wound_Out, Wound_Back, Wound_Up),
   --  the swing bowed out round the head (Swing_Out), the other arm across the chest with its elbow
   --  down, the chest turned back with the swing and a
   --  little past as it strikes (Chop_Turn, Chop_Follow), the head turned back to the trunk and tipped
   --  less (Chop_Look).  First values.  False (the game's --no-clear-of-head): as they were.
   Mouth_Clear : constant := 0.13;    --  the wrist this far before the face at the mouth (m),
   Mouth_Drop  : constant := 0.06;    --  and this far under the mouth's row, so that the hand rises to it
   Mouth_Up_Px : constant := 1.5;     --  the mouth's row over the chin's foot (body pixels: Castle.Bodies'
                                      --  Face_Top and Mouth_Down on a head of seven or eight)
   Aim_Turn    : constant := 1.0;     --  rad: all but side on, the bow's shoulder to the mark
   Bow_Reach   : constant := 0.92;    --  the bow arm toward the mark, of its length: all but straight
   Upright     : constant := 0.25;    --  aiming and chopping, the trunk bent this share of what other work bends it
   Wound_Out   : constant := 0.32;    --  m to the side of the dominant hand (a serf of 1.6 m; in proportion),
   Wound_Back  : constant := 0.10;    --  behind the hips (likewise),
   Wound_Up    : constant := 0.6;     --  and over them, of the trunk from the hips to the head's foot (a
                                      --  child's head is the larger share of it)
   Hit_Up      : constant := 0.53;    --  the stroke into the trunk this far up the same (0.3 m as it was)
   Swing_Out   : constant := 0.12;    --  m: the swing bowed out to that side halfway, round the head
   Chop_Look   : constant := 0.2;     --  rad, the head tipped to the trunk (at other work 0.45)
   Chop_Turn   : constant := 0.45;    --  rad, wound up
   Chop_Follow : constant := 0.12;    --  rad, past, at the trunk

   Axe_Grip : Boolean := True;
   --  The low chop's axe held as John says (2026-11-24, evening: "keep the low chop, but you have hands
   --  the wrong way around, the opposite arm holds the base of the axe handle, the main hand holds the
   --  center of the axe"): the off hand at the haft's end, the dominant hand Grip_Apart further up it,
   --  at the axe's middle, or as far up it as its arm reaches (at the end of the stroke, the arms out,
   --  a short serf's slides down toward the end); the axe and its stroke where they were, so that its
   --  bit meets the trunk as before.  As it was, the dominant hand at the end and the other a hand's
   --  breadth up the haft.  With
   --  Clear_Of_Head off the chop is main's, its grip with it.  False (the game's --no-axe-grip): as it
   --  was.
   Grip_Apart  : constant := 0.22;    --  m, the dominant hand up the haft from the other (the axe is 0.55 m:
                                      --  Castle.Props.Axe; the end hand 5 cm up from its end),
   Grip_Reach  : constant := 0.97;    --  or as far up it as this share of its arm reaches from its shoulder
   Grip_Least  : constant := 0.1;     --  m, and no nearer the other hand than this (the old grip's)

   Axe_Edge : Boolean := True;
   --  The low chop's axe turned with its edge in line with the swing (John, 2026-11-24, evening, seeing
   --  the grip in the test windows: "a lot better but the edge of the axe needs to be in line with the
   --  swing, right now the serf is hitting the tree with the side of the axe").  The bit was turned
   --  forward and down, as for main's chop from overhead; the low chop sweeps the axe round the body from
   --  out behind the dominant side across the front, so it met the trunk with its flat.  Now the edge
   --  leads the way the axe's head goes round the body.  With Clear_Of_Head off the chop is main's, its
   --  axe with it.  False (the game's --no-axe-edge): as it was.
   function Axe_Held (I : Positive; F : Castle.Poses.Frames) return Castle.Poses.Frame;
   function Axe_Bit (Tool : Castle.Poses.Frame) return Vec3;
   --  Fraction of one swing when the blade arrives at the cut.
   Axe_Contact : constant := 0.79;
   Axe_Wound   : constant := 0.55;
   --  The axe as it is drawn in serf I's hands, given its frames F (serf_check: its edge and its swing).

   Hands_Before_Chest : Boolean := True;
   --  Eating (Eat, Sit_Eat), the hands are placed before the chest as it
   --  leans and bends (the food held a hand's breadth off its front, the
   --  other hand going between it and the mouth) and the elbows go down by
   --  the ribs.  (John, 2026-11-22, with two pictures of serfs on a seat:
   --  "serfs arms and hands are behind there back when they sit down to
   --  eat".  The hands had been placed 20 cm before the hips, whatever the
   --  trunk did: with the lean and the bend of an eater that is inside the
   --  chest, a hand's breadth from its middle, and an arm solved to there
   --  with its elbow back had the elbow behind the back and the forearm
   --  through the body; standing eaters the same.)  False (the game's
   --  --no-chest-hands): as it was.  Drawing only.
   type Tool_View is record
      Issued : Boolean := False;  --  lineups still show a job's standard outfit
      Gear : Castle.Equipment.Kit := Castle.Equipment.Empty;
      Work : Castle.Equipment.Hand_Work := Castle.Equipment.At_Rest;
   end record;
   procedure Drive (I : Positive; Where : Vec3; M : Motion_Kind; Spot : Vec3; Log : Boolean := False;
                    Buckets : Boolean := False; Across : Boolean := False; Shoulder : Boolean := False;
                    Bowl : Boolean := False; Lead : Boolean := False; Grip_Half : Float := 0.0;
                    Building : Castle.Construction.Stroke := Castle.Construction.At_Rest;
                    Tools : Tool_View := (others => <>); Dining : Boolean := False;
                    Cutting : Castle.Construction.Axe_Stroke := Castle.Construction.Axe_Down;
                    Dig_Phase : Float := -1.0; Drink_Phase : Float := -1.0; Work_Step : Boolean := False;
                    Fork_Clear : Boolean := True; Muck_Stall : Float := -1.0);
   --  Where: the feet; Spot: what the hands go to (picking, putting down,
   --  the axe's mark).  Log: a load on the shoulder (a log, a sheaf).
   --  Buckets: one in each hand, so the arms hang a little out from the
   --  body and hardly swing.  Across: the load lies across both shoulders
   --  (a deer; with Log): see Across_Back.  Shoulder: the load lies on the
   --  off shoulder where Log_Rest says (a log, a sheaf, a sack, a ladder;
   --  with Log: not the shafts of the cart one tows): see Loads_Clear.
   --  Bowl: a bowl in the off hand (see Bowls). Dining sets it on the
   --  table at Spot and brings a spoon to the mouth with the other hand.
   --  Lead: a horse's lead in the dominant hand.
   --  Grip_Half gives half the width in metres of the log or sheaf to steady.
   --  Leave it zero for loads with a different grip.
   --  Building follows the colony's work clock for timber and thatch.
   --  Muck_Stall is one full 0 .. 1 sweep of the stall bed at Spot
   --  with an issued shovel. It takes precedence over Dig_Phase.
   Building_Tools : Boolean := True;

   --  Leading a horse (John, 2026-11-25: "serfs leading horses pulling carts"): one driven with a Lead
   --  holds the lead in its dominant hand a little behind its hip and out from it, the horse's head
   --  behind it, and the arm does not swing; the game draws the lead from that hand to the horse's
   --  halter (Castle.Props.Lead_Rope).  First values.
   procedure Hold_Lead (I : Positive; Halter : Vec3);
   --  After Drive, before Update. Swing faces the bed and steps round
   --  a wheel. A pull faces away with the shafts beside the hips.
   procedure Hold_Shafts (I : Positive; Cart : Vec3; Turn : Float; Swing : Boolean);
   --  After Drive. Across points from the worker across the bed.
   --  The same path runs backwards when lifting a load off the cart.
   procedure Work_At_Rail (I : Positive; Across : Vec3; Rest : Castle.Poses.Frame;
                           Board_Z, Clear_Z, Half, Progress : Float; Stowing : Boolean);
   --  The tied canvas, rods and bedrolls come over a higher side
   --  rail. Away from the cart, kneel to set down or retrieve the load.
   procedure Work_With_Pack (I : Positive; Across, Place : Vec3; Turn, Half, Progress : Float;
                             Stowing : Boolean; Cart_Z : Float := -1.0; Rim_Clearance : Float := 0.71);
   --  The frame moves about its sill. Fold is zero upright and one
   --  with the disassembled pieces resting on the ground.
   procedure Raise_Rack (I : Positive; Rack : Castle.Poses.Frame; Fold : Float);
   --  After lowering the smoking rack, before Update. Grip is the
   --  midpoint of the two palms in world metres. Along points to
   --  the right along its front bar. Progress spans assembly alone.
   procedure Fit_Parcel (I : Positive; Grip, Along : Vec3; Progress : Float);
   --  The log moves lengthwise on the shoulder, broadside into its slot.
   --  Across points into the rack. The indoor rack has a board overhead.
   procedure Work_At_Rack (I : Positive; Across, Rest : Vec3; Outside : Boolean; Slot : Positive;
                           Progress : Float; Stowing : Boolean);
   --  Draw a log or tied sheaf out by its exposed end and take it to
   --  the shoulder. A sheaf comes from Piles.Untie with its knot out.
   procedure Work_At_Pile (I : Positive; Rest : Castle.Poses.Frame; Progress : Float; Stowing : Boolean;
                           Share : Float := 1.0);
   --  After Drive. Lower the carried tie at Spot, loosen the binding
   --  and spread the straw to either side. Share matches the shoulder load.
   procedure Bed_Stall (I : Positive; Progress, Share : Float);
   --  After Drive. Contact is on the ground under the first binding.
   --  The tied sheaf turns lengthwise onto Across. At Pallet_Open the
   --  bedding on the ground takes over from the load in the hands.
   Pallet_Open : constant := Castle.Pallets.Unbind;
   procedure Lay_Pallet (I : Positive; Progress, Share : Float; Contact, Across : Vec3);
   --  After Drive, while paused face the other person. Partner is their
   --  position at the feet. Phase spans one exchange and stops with play.
   procedure Converse (I : Positive; Partner : Vec3; Speaking : Boolean; Phase : Float);
   procedure Work_Hive (I : Positive; Action : Castle.Poses.Hive_Work; Phase : Float; Base : Vec3);
   --  After Drive.  Phase spans one task.  Base is the skep's centre on
   --  the board, or the branch cluster for a catch.  Carry follows the body.
   type Fishing_Work is (No_Fishing, Take_Rod, Carry_Rod, Cast_Line, Hold_Line, Retrieve_Line, Give_Catch, Return_Rod);
   Catch_Hooked   : constant := 0.10;   --  the string appears below the float on a successful retrieve
   Catch_Transfer : constant := 0.68;   --  Give_Catch lets go; the pair falls to the pile by phase 1
   function Rod_In_Hand (Action : Fishing_Work; Phase : Float) return Boolean;
   --  After Drive (Stand or Walk). Phase spans ONE action, 0 .. 1.
   --  Target is the float on the water, or the store's handover point.
   --  Give Take_Rod and Return_Rod the same frame and slot as Put_Stored.
   --  Has_Catch marks a successful retrieve or a loaded carry. Give_Catch
   --  releases its load at Catch_Transfer. Submit draws what is in hand.
   procedure Work_Rod (I : Positive; Action : Fishing_Work; Phase : Float; Target : Vec3 := (0.0, 0.0, 0.0);
                       Rack : Castle.Poses.Frame := (others => <>); Which : Positive := 1;
                       Has_Catch : Boolean := False; Lake_Fish : Natural := 0; Raise_By : Float := 0.0);
   --  Raise_By tips the carried pole up on a confined approach.
   --  Lake_Fish counts only the fish still on this line. For a lake
   --  Give_Catch, Rack is the frame of the next vacant hook.
   procedure Work_With_Tray (I : Positive; Across : Vec3; Board_Z, Progress : Float; Stowing : Boolean;
                             Places : Castle.Props.Stone_Places);
   --  After Drive. One or two whole fish over the side of the cart that
   --  stands at Cart, to or from Places on its bed (Castle.Fish_Stock.On_Cart).
   --  Submit draws them from the palms, in place of the pair Drive was given.
   procedure Work_With_Fish (I : Positive; Across, Cart : Vec3; Progress : Float; Stowing : Boolean;
                             Places : Castle.Fish_Stock.Resting)
     with Pre => Places'Length in 1 .. 2;
   function Rail_Load (I : Positive) return Castle.Poses.Frame;
   --  After updating both figures, give a driven handler the horse's
   --  noseband position for this frame. Drive releases the old point.
   Lead_Out  : constant := 0.06;   --  m out from the hip
   Lead_Back : constant := 0.16;   --  m behind it
   Lead_Up   : constant := 0.02;   --  m over it (a serf of 1.6 m; in proportion)

   Bowls : Boolean := True;
   --  A bowl to eat from (John, 2026-11-24: "let's also add a bowl for eating when they pick up food from
   --  the pot or the stores"): one driven with a Bowl holds it in the off hand before the chest, where
   --  an eater held its food, walking with it too (from the pot to its place at the fire), and eats from
   --  it; the game draws it there (Bowl_Rest; Castle.Props.Bowl, of stew or of raw food) for whoever
   --  Castle.Colony.Bowl_Of says.  False (the game's --no-bowl): no bowl, the hands as they were.
   function Bowl_Rest (I : Positive) return Vec3;
   --  Where the foot of a bowl in the off hand stands: on the hand, as last animated.

   Across_Back : Boolean := True;
   --  On the reference body, a load across both shoulders (a deer brought home) lies behind the head
   --  (John, 2026-11-24, "carrying deer" among the animations to double check: placed by the shoulders'
   --  height alone, as it was, the deer's body went through the head, larger since the voxel people):
   --  its middle Across_Rest, behind the head at its widest back (its hair with it) by half the load's
   --  depth and Across_Clear, at the shoulders' top; the carrier leans into it (Across_Lean) and looks down
   --  a little and hardly turns its head (Across_Look, Across_Still), and both hands hold its legs at the chest's sides (Across_Fwd, Across_Down,
   --  Across_Out), the legs straight over the outside of the shoulders through the hands and down
   --  (Deer_Across: bent, a deer's legs bend toward its middle, the head).  First values.  False
   --  (the game's --no-across-back): as it was, the off hand up as for a log.
   Across_Lean  : constant := 0.22;   --  rad
   Across_Clear : constant := 0.07;   --  m between the head's back (long hair hanging down it) and the load:
                                      --  leant into, what hangs below the head swings back
   Across_Look  : constant := 0.15;   --  rad
   Across_Still : constant := 0.8;    --  the head's turning held back by this share under the load
   Across_Fwd   : constant := 0.04;   --  m: the hands this far before the shoulders' joints,
   Across_Down  : constant := 0.22;   --  this far under the shoulders' top,
   Across_Out   : constant := 0.10;   --  and this far out from the joints: the legs come straight over the
                                      --  outside of the shoulders, clear of the head, down past the hands
   function Across_Rest (I : Positive; Half_Depth : Float) return Vec3;
   --  The middle of a load across the shoulders, Half_Depth from its front to its middle (metres), as
   --  last animated: with Across_Back, behind the head; else where it was, Shoulders_Top and 8 cm up.
   function Deer_Across (I : Positive; C : Castle.Deer.Class) return Castle.Deer.Pose;
   --  A deer of class C across serf I's shoulders, as the game draws it (Castle.Deer.Solve it): its
   --  spine across them, the hindquarters to the right, its head hanging; at Across_Rest by half its
   --  width (three pixels at a doe's size), its legs over the shoulders to the hands, the forelegs in
   --  the left and the hind in the right (with Across_Back; else hanging, as it was).
   Turn_Paced : Boolean := True;
   --  A turn comes on and goes off at a walk (John, 2026-12-05: "serfs snap back and fourth when building
   --  the stables ... they walk through the square and then speed up real fast moving to the corner of the
   --  square"): the turn a serf is drawn through (Turn_About) changes no faster than moves it sideways at
   --  Turn_Crab of its own pace, or at Turn_Slide if that is more (one standing: at a walk).  False (the
   --  game's --no-turn-pace): six sevenths of the way in a third of a second, however far that is, as before.
   --  (Turn_Crab is also what the game puts a building's turn on by, further out: Part_Out there.  At 1 one
   --  walking straight in is drawn 1.4 times as fast as it walks, from 1.2 times as far out again as where
   --  the turn is whole; at 0.75, a quarter faster, from 1.85 times as far, and it was drawn six metres
   --  aside while still at the stockpile across the square.)
   Turn_Crab  : constant := 1.0;      --  of its pace (first values: his to tune)
   Turn_Slide : constant := 1.3;      --  m/s
   procedure Turn_About (I : Positive; Pivot : Vec3; Radians : Float);
   --  Serf I is drawn turned Radians about the upright through Pivot, all of
   --  it and whatever is placed from it (a building drawn turned, John,
   --  2026-11-19: what is within its walls is drawn through its turn).
   --  Drawing only: where it stands and how it is animated are as they
   --  were (Where is not turned).  Asked each frame as Perch is; 0: not.
   --  It comes on and goes off over a moment, so one walking in at a turned
   --  doorway, or a builder coming to a turned house, does not jump.
   procedure Perch (I : Positive; Up : Float; Foot, Top : Vec3 := (0.0, 0.0, 0.0);
                    Progress : Float := -1.0; Hoist : Float := -1.0);
   --  Link two thatchers after Drive. Draw their shared bunch only
   --  once, when both pairs of hands have been solved for this frame.
   procedure Pass_Thatch (Lead, Receiver : Positive);
   --  After Drive and Perch, in the same world frame as the worker.
   --  Phase 0 is the ground, 1 the working deck. At the foot of
   --  the ladder, Opening goes from 0 folded to 1 pinned, or back
   --  when packing. Pass No_Scaffold when the worker leaves.
   --  At full height, Offset is signed metres across the boards.
   --  Walking keeps work stowed even on the last step back to the rails.
   procedure On_Scaffold (I : Positive; S : Castle.Construction.Scaffold; Phase : Float; Opening : Float := 1.0;
                          Offset : Float := 0.0; Walking : Boolean := False);
   --  Same frame on both journeys. Held rises from 0 at the rack to
   --  1 lifted. Stride eases to zero at either end of the walk.
   procedure Carry_Scaffold (I : Positive; Bearing : Vec3; Held, Stride : Float);
   function Scaffold_In_Hand (I : Positive) return Castle.Construction.Scaffold;
   function Fitting_Rungs (I : Positive) return Boolean;
   function Fork_Of (I : Positive) return Castle.Wrights.Thatch_Fork;
   function Ladder_Frame (I : Positive) return Castle.Poses.Frame;
   --  Hoist from the off shoulder (0) to the standing ladder (1).
   --  Use the simulation's progress from the foot (0) to the working
   --  rung (1). Older games ease the whole body to Up metres instead.
   procedure Lie_Facing (I : Positive; On : Boolean; P : Vec3 := (0.0, 0.0, 0.0);
                         Pallet_Top : Float := -1.0; Tuck_M : Float := 0.0);
   --  Slide toward the wall through the roll, then rise at the shelf.
   --  Pallet_Top is the surface of the straw, in world metres, when
   --  the sleeper reached their own mat. Leave it unset for bare ground.
   --  Asleep on its side, serf I turns its face to P (the fire it lies
   --  across the way to): which side it lies on follows from the way it
   --  lies.  Off (as every serf starts): the side that is its own.
   function Log_Rest (I : Positive; Half_W : Float := 0.0; Half_Length : Float := 0.35) return Vec3;
   --  Where the middle of the underside of a shoulder load sits (the top of
   --  the off shoulder, beside the head), as last animated.  Half_W: half
   --  the load's width across the shoulder (metres; see Loads_Clear).
   --  For short loads, give the half length along the line of travel
   --  so the front edge stays beyond the fingers.

   Loads_Clear : Boolean := True;
   --  On the reference body, a load on the shoulder kept clear of the head (John, 2026-11-24, "all the
   --  animations we need to double check": a log, a sheaf, a sack or a ladder rested on the off
   --  shoulder's top 6 cm out from its joint, as it was, and the reference body's head is a voxel of
   --  hair wider, so that a sack lay against the cheek and the ladder, lying flat, through the head):
   --  Log_Rest asked with the load's half width rests it out from the head at its widest (its hair, ears
   --  or hood) by that and Load_Clear; the head turns little under it (Load_Still); the other hand
   --  steadies it before the shoulder, out of the face's way (Steady_Out, Steady_Fwd, Steady_Down: it was
   --  before the chin, in the head of every one of sixty, serf_check "hands at work"); the game carries the
   --  ladder on its edge, a rail on the shoulder.  First values.  False (the game's --no-loads-clear): as
   --  it was.
   Load_Clear : constant := 0.06;   --  m between the head at its widest and the load
   Load_Still : constant := 0.9;    --  the head's turning held back by this share under a load on the shoulder
   Load_Grip : Boolean := True;     --  brace a log or sheaf from underneath, including the first frame after load
   Steady_Out  : constant := 0.12;  --  m: the other hand steadies the load this far out from its shoulder's
   Steady_Fwd  : constant := 0.15;  --  joint, this far before it,
   Steady_Down : constant := 0.06;  --  and this far under the shoulders' top (it was before the chin)
   function Hand_At (I : Positive; S : Side) return Vec3;   --  the wrist, as last animated
   function Heading (I : Positive) return Float;   --  the way the body faces, as last animated
   function Shoulders_Top (I : Positive) return Vec3;
   --  The middle of the tops of the shoulders, behind the neck: where a
   --  load across both shoulders rests, as last animated.
   function Cloak_Of (I : Positive) return RGB;    --  the colour of its cloak, worn or not
   function Height_Of (I : Positive) return Float; --  metres, soles to crown
   function Lies (I : Positive) return Float;      --  how far it is lying down, 0 .. 1, as last animated
   procedure Lying_Frame (I : Positive; Hips, Along, Belly : out Vec3);
   --  Lying: the ground point under its hips, the way from its hips to its
   --  head, and the way its belly faces (both level, unit), as last animated:
   --  where a cloak spread over it goes.
   function Age_Of (I : Positive) return Float;
   procedure Restyle (I : Positive; O : Outfit; G : Genome);  --  a birthday or change of job
   procedure Restyle (I : Positive; O : Outfit);   --  dressed for another job
   procedure Clear;                                --  every serf gone (a save loaded)

   procedure Update (Dt : Float; Eye : Vec3);
   --  After the horse has stepped, before submitting either figure.
   procedure Ride (I : Positive; Saddle : Castle.Poses.Frame; Ground : Vec3; Down : Float);
   --  Dt seconds of animation (any frame time; the filters are exact).

   procedure Submit;
   --  Every serf into Castle.Figures for this frame.

   function Count return Natural;
   function Describe (I : Positive) return String;
   function Dominant (I : Positive) return Side;   --  its dominant hand (serf_check's grip)
   function Where (I : Positive) return Vec3;   --  the ground point under serf I
   function Posed (I : Positive) return Castle.Poses.Pose;   --  as last animated
   function Frames_Of (I : Positive) return Castle.Poses.Frames;   --  its bones in the world, as last submitted
   function Frames_Home (I : Positive) return Castle.Poses.Frames;
   --  The same before any turn (Turn_About): where it stands on the map, for
   --  whatever is worked out there and drawn through the turn afterwards
   --  (its cloak: Castle.Cloth).
   function Rig_Of (I : Positive) return Rig;

   function Ground_At (X, Y, Near_Z : Float) return Float;
   --  The top of the ground under (X, Y) near height Near_Z (metres): the
   --  first solid block, scanning down from a metre above, with room over
   --  it.  Near_Z when nothing is loaded there.

end Castle.Serfs;
