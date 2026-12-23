with Castle.Cloth;
with Castle.Arable;
with Castle.Bodies;
with Castle.Figures;
with Castle.Hash;
with Castle.Poses;
with Castle.Equipment;
with Castle.Caravan;
with Castle.Canvas;
with Castle.Construction;
with Castle.Workrooms;
with Castle.Math; use Castle.Math;

--  Things lying about, drawn the way people are (Castle.Figures: boxes on
--  the 5 cm pixel grid with a painted skin): the basket of berries, a
--  gatherer's load, the log, a forester's, and a porter's sheaves, stones
--  and buckets; they are how a stockpile cell shows what it holds.
package Castle.Props is

   --  Local X points through the entrance towards the keeper, Y runs
   --  along the bench. All dimensions are in metres above the base.
   Apiary_Deck_M : constant := 0.86;
   Skep_Offset_M : constant := 0.42;
   Skep_Radius_M : constant := 0.26;
   Skep_Height_M : constant := 0.55;
   function Skep_Top (Fraction : Float) return Float;
   function Skep_Radius (Fraction : Float) return Float;
   procedure Put_Skep (F : Castle.Poses.Frame; Fraction : Float := 1.0);
   procedure Put_Apiary (Base : Castle.Poses.Frame; Raising, Weaving : Float;
                         Skeps, Occupied, Selected : Natural; Tilt : Float; Flying : Boolean; Seconds : Float;
                         Missing : Natural := 0);
   procedure Put_Swarm (Branch : Vec3; Seconds : Float);
   type Bee_Tool is (Straw_Rope, Smoke_Twist, Comb_Knife, Honeycomb, Pouring_Honey);
   function Keeper_Tool (Part : Bee_Tool) return Castle.Figures.Look_Id;
   --  Stretch the rope and honey stream between endpoints. Other pieces
   --  run along Z from the palm, the broad face of the comb along X.

   function Honey_Jar (Covered : Boolean := True) return Castle.Figures.Look_Id;
   function Wax_Cakes return Castle.Figures.Look_Id;
   procedure Put_Hive_Boards (Base : Castle.Poses.Frame);

   function Basket return Castle.Figures.Look_Id;
   --  A wicker basket 30 cm across, heaped with berries; made the first time.
   Basket_Tall : constant := 0.2;    --  m: its wicker, to the rim (the heap stands 5 cm over it): what a
                                     --  basket stood on another is lifted by
   type Heap_Kind is (Berry_Heap, Vegetable_Heap, Apple_Heap, Grain_Heap);
   function Basket_Of (Heap : Heap_Kind) return Castle.Figures.Look_Id;
   --  The same basket heaped with berries, roots and greens, or apples.

   function Log return Castle.Figures.Look_Id;
   Log_Half_M : constant := 2.0 * Castle.Bodies.Px;
   --  A bucked log 1 m long and 20 cm thick, lying along the prop's own X
   --  (the Turn direction), its underside at the ground point: bark along
   --  it, pale end grain with rings at both ends.

   function Sheaf return Castle.Figures.Look_Id;
   Sheaf_Half_M : constant := 2.5 * Castle.Bodies.Px;
   --  A sheaf of straw 80 cm long, tied round the middle, lying along X.
   --  A shallow wicker tray with two raised willow grips. Count is
   --  the number already in the worker's load, up to four stones.
   Tray_Half : constant := 0.22;
   Tray_Grip : constant := 0.21;
   function Stone_Tray (Count : Natural) return Castle.Figures.Look_Id;
   function Stone_In_Tray (N : Positive) return Vec3;  --  centre relative to the tray's base

   function Stone return Castle.Figures.Look_Id;
   --  A fieldstone 20 x 15 x 15 cm.
   function Clod return Castle.Figures.Look_Id;
   --  A clod of earth 25 x 25 x 20 cm: a heap of them is earth in store.
   function Cloak_Folded (C : Castle.Bodies.RGB) return Castle.Figures.Look_Id;
   --  A cloak of that colour folded and set down: 45 x 30 x 8 cm, its
   --  middle at the origin.
   function Cloak_Spread (C : Castle.Bodies.RGB) return Castle.Figures.Look_Id;
   procedure Put_Cloth (C : Castle.Cloth.Cloth_Id; Colour : Castle.Bodies.RGB;
                        Pivot : Vec3 := (0.0, 0.0, 0.0); Radians : Float := 0.0;
                        Inside_Up : Boolean := False);
   --  Inside_Up shows the same cloak turned back over its sleeping owner.

   --  (Radians /= 0: drawn turned about the upright through Pivot: a sheet
   --  lying in a building that is drawn turned)
   --  A sheet of cloth as it lies now (Castle.Cloth), in that wool: a thin
   --  panel of it between each four points, each panel a box on a bone of
   --  its own (two figures; the bow's way), sharp-edged so that they meet.
   --  After Castle.Serfs.Submit, like Put.
   --  The same cloak spread over a sleeper who lies on its side: a low mound
   --  along the prop's X, highest over the shoulders (toward +X) and lower
   --  over the legs, for someone 1.7 m tall (Put_In it in a frame scaled for
   --  the rest); the origin is on the ground under the middle of the sleeper
   --  at its hips.  The head lies out of it, past its +X end.
   Pallet_Height_M : constant := 0.10;
   function Pallet return Castle.Figures.Look_Id;
   --  Lashed straw on a plaited mat, 1.9 x 0.8 m, a hand deep.
   --  Head roll at -X, middle at the origin.
   function Pallet_Body return Castle.Figures.Look_Id;
   --  The same mat and lashings before the bolster settles.
   function Pallet_Roll return Castle.Figures.Look_Id;
   --  Centred on the origin, 65 cm along Y, radius 12.5 cm.
   --  At rest its centre is (-0.78, 0, 0.1095) m on the mat,
   --  with axes scaled by (1.2, 1, 0.228).
   function Sleeper_Top (Made : Boolean; Feet, Sleeper : Vec3) return Float is
     (if Made and then Dot (Sleeper - Feet, Sleeper - Feet) < 0.01 then Feet.Z + Pallet_Height_M else -1.0);
   --  The sleeper must have reached the foot of this bed. A blocked
   --  doorway can leave its owner sleeping elsewhere on bare ground.
   procedure Put_Stall_Straw (Front, Back, Pivot : Vec3; Turn : Float; Count : Natural);
   --  Front and Back are the centres of the outer gables before turning.
   --  Keep the entry clear and bed each of the following Count bays.
   procedure Put_Stall_Bed (Front, Back, Pivot : Vec3; Turn : Float; Bay : Positive;
                            Wear : Natural := 0; Dirty : Boolean := False);
   --  One bay after the entry. Wear is the number of nights spent
   --  on this bedding, up to five. Mucking clears the dirty strip
   --  but leaves the trampled straw until a fresh sheaf arrives.
   procedure Spread_Litter (Base : Castle.Poses.Frame; Bay : Positive := 1; Wear : Natural := 0);
   --  Base scales from a loosened tie to the full spread in one bay.
   function Muck_Heap (Loads : Positive) return Castle.Figures.Look_Id;
   --  Centre of the base, X along the heap. One, 2-3, 4-7 and 8+
   --  cleanings share four sizes, at most 1.5 x 1.0 x 0.75 m.
   function Muck_Clump return Castle.Figures.Look_Id;
   --  One spadeful resting on the XY plane, 20 x 22 x 9 cm.

   type Hearth_State is (Hearth_Cold, Hearth_Heating, Hearth_Banked);
   Hearth_Fed : constant := 0.63;
   Hearth_Fuel_At : constant Vec3 := (0.0, 0.055, 0.0585);
   --  Phase and local position where the hand releases the split.
   function Hearth_At (Hours : Float; Phase : Float := 0.0) return Hearth_State is
     (if Phase >= Hearth_Fed or else Hours > 2.0 then Hearth_Heating
      elsif Hours > 0.0 then Hearth_Banked else Hearth_Cold);
   function Covered_Hearth (State : Hearth_State := Hearth_Cold) return Castle.Figures.Look_Id;
   --  Clay hearth with its fire cover in place. X along the wall.
   --  A small pool of light under the cover fades before the outer wall.
   Hearth_Reach_M : constant := 0.78;
   Hearth_Spill_M : constant := 0.15;
   function Hearth_Strength (State : Hearth_State) return Float is
     (case State is when Hearth_Cold => 0.0, when Hearth_Heating => 0.73, when Hearth_Banked => 0.38);
   Hearth_Handle_M : constant := 0.17;
   --  Floor centre as origin. +Y is towards the room. Workers take
   --  hold of the loop at Hearth_Handle_M along the cover's local Z.
   function Hearth_Cover_At (Base : Castle.Poses.Frame; Phase : Float) return Castle.Poses.Frame;
   procedure Put_Hearth (Base : Castle.Poses.Frame; State : Hearth_State; Phase : Float := 0.0);
   Bail_M : constant := 0.27;
   function Pail (Full : Boolean) return Castle.Figures.Look_Id;
   function Bucket return Castle.Figures.Look_Id;
   --  Base at the ground point, rim at 19 cm, bail through the palm.

   function Bowl (Stew : Boolean) return Castle.Figures.Look_Id;
   --  A turned wooden bowl 18 cm across and 7 cm deep, pale wood with a paler lip, full: of stew, or of raw food
   --  (berries, apples, roots); its foot at the origin.
   --  Bowl_Shape (John, 2026-11-27: "We need to fix the bowl that they eat from, make it a bit larger and
   --  shaped better", read first as the horses' trough, built; and of this bowl, 2026-11-28: "switch on the
   --  larger bowl as well"; first values): 22 cm across at its lip and 9 cm deep, of three boxes: a foot
   --  10 cm across, a body that narrows from the lip to 12 cm over it, and the food heaped a little over the
   --  lip.  False (the game's --no-bowl-shape): the one box of 18 cm.  Set before a bowl is first drawn.
   Bowl_Shape : Boolean := True;
   --  Kit_With_Loads (his answer of 2026-11-29 to what he might take for a fault, "Yes I take those all as
   --  faults that need fixed": of them, the kit cart's own chest and tools not drawn while it carries a
   --  stockhand's loads): the kit cart's kit drawn packed at the front of its bed while loads lie on it, the
   --  sacks behind (Put_Cart).  False (the game's --no-kit-with-loads): the sacks alone, as before.
   Kit_With_Loads : Boolean := True;

   Shovel_Hook_M : constant := 0.755;  --  edge to the palm at the rack
   Shovel_Carry_M : constant := 0.54;  --  edge to the balance point on the walk
   Shovel_Grip_M : constant := 1.05;   --  from a shovel's edge to the top of its haft
   Shovel_Bar_M  : constant := 20.75 * Castle.Bodies.Px;  --  centre of the cross grip
   function Spadeful return Castle.Figures.Look_Id;
   --  Loose soil on the blade, centred on the middle of the load.
   function Shovel return Castle.Figures.Look_Id;
   --  A wooden spade shod with iron: a blade 20 cm wide and 28 tall, its edge iron, on a haft of ash
   --  with a crutch at its top, 1.05 m from the edge to the crutch.  Its edge's middle at the origin,
   --  the haft up the prop's Z, the blade's face toward its Y.

   --  The builder's kit. Origin at the grip, +Z along the handle, +Y
   --  toward the working face. Lengths are in body pixels.
   Mallet_Reach : constant := 4.0;
   Mallet_Face  : constant := 2.0;
   Gouge_Reach  : constant := 3.8;
   Paddle_Reach : constant := 4.8;
   Paddle_Face  : constant := 0.8;
   Work_Top     : constant := 3.0;
   function Mallet return Castle.Figures.Look_Id;
   --  Pincers point along +Y from the builder's palm. The oak pin
   --  starts between the jaws and runs into the lap in that direction.
   Jaw_Reach : constant := 2.9;
   function Pincers return Castle.Figures.Look_Id;
   function Oak_Pin return Castle.Figures.Look_Id;
   function Wattle_Piece return Castle.Figures.Look_Id;
   function Joiners_Sign return Castle.Figures.Look_Id;
   procedure Put_Tool_Rack (Base : Castle.Poses.Frame; Stock : Castle.Equipment.Counts;
                            Bows_In_Service : Natural := 0);
   --  One of the staged logs can be on the bench as an unfinished piece.
   procedure Put_Bench (Base : Castle.Poses.Frame; Standing : Boolean; Logs : Natural;
                        Order : Castle.Equipment.Project; In_Hand : Boolean := False);
   --  Base.Y points from the street into the house. The posts, canopy
   --  and trestle all share that frame, including on a diagonal street.
   --  Eave is the height of the main roof's edge above the pad.
   --  At a gable wall (zero) the shutters retain their hipped roof.
   procedure Put_Shed (Base : Castle.Poses.Frame; Stage : Castle.Equipment.Shed_Stage;
                       Logs : Natural; Order : Castle.Equipment.Project; In_Hand : Boolean := False;
                       Cutaway : Boolean := False; Room : Castle.Equipment.Room_Stage := Castle.Equipment.Open_Shop;
                       Boards : Natural := 0; Eave : Float := 0.0);
   procedure Put_Timber_Store (P : Castle.Workrooms.Store_Plan; S : Castle.Workrooms.Timber_Store;
                               Cutaway : Boolean := False);
   procedure Put_Workroom (P : Castle.Workrooms.Plan; Stage : Castle.Equipment.Room_Stage;
                           Logs : Castle.Equipment.Rack_Count; Cut_Screen, Cut_Return : Boolean := False);
   --  Three split boards, a pair of trestles and a keyed stretcher.
   --  The same pieces travel lengthwise on the shoulder.
   Table_Half_M : constant := 2.4 * Castle.Bodies.Px;
   Stool_Half_M : constant := 3.12 * Castle.Bodies.Px;
   Stool_Half_Length : constant := 3.6 * Castle.Bodies.Px;
   procedure Put_Stool (Base : Castle.Poses.Frame);
   procedure Put_Rack_Top (Base : Castle.Poses.Frame; Wide : Boolean := False);
   --  A shelf travels flat on the shoulder. Base is the centre of
   --  the two hooks once the backboard has been fixed to the wall.
   procedure Put_Tool_Shelf (Base : Castle.Poses.Frame);
   function Table_Grip (Progress : Float) return Vec3;
   procedure Put_Table (Base : Castle.Poses.Frame; Progress : Float := 1.0);
   --  A small wooden eating spoon, grip at the origin, scoop along +Y.
   Spoon_Reach : constant := 3.3 * Castle.Bodies.Px;
   function Eating_Spoon return Castle.Figures.Look_Id;
   function Drinking_Cup (Full : Boolean) return Castle.Figures.Look_Id;
   function Ladle return Castle.Figures.Look_Id;
   Ladle_Length : constant := 0.74;  --  grip to bowl
   --  On a hook the pick hangs 10 cm below the eye. At work the
   --  lower hand holds it 50 cm below the eye. The point leads on +Y.
   Pick_Hook_M : constant := 0.10;
   Pick_Eye_M : constant := 0.50;
   Pick_Point_M : constant := 0.13;
   --  The inside of the reaping hook measured from the closed palm.
   Sickle_In_M : constant := 0.095;
   Sickle_Edge_M : constant := (3.25 + 2.22 - 0.32) * Castle.Bodies.Px;
   function Stems (Grain : Boolean) return Castle.Figures.Look_Id;
   procedure Put_Tool (T : Castle.Equipment.Tool; Grip : Castle.Poses.Frame);
   function Gouge return Castle.Figures.Look_Id;
   function Bowl_Blank return Castle.Figures.Look_Id;
   function Stave_Pair return Castle.Figures.Look_Id;
   function Wedged_Haft return Castle.Figures.Look_Id;
   function Thatch_Paddle return Castle.Figures.Look_Id;
   function Post_Block return Castle.Figures.Look_Id;
   function Post_End (Seated : Boolean := False) return Castle.Figures.Look_Id;
   function Pegged_Joint (Seated : Boolean := False) return Castle.Figures.Look_Id;
   function Straw_Bunch return Castle.Figures.Look_Id;
   function Daub_Pat return Castle.Figures.Look_Id;

   function Joint return Castle.Figures.Look_Id;
   --  A tied cut of venison. Its underside rests on a board.
   procedure Put_Pack (Ground : Vec3; Turn : Float; Kind : Castle.Caravan.Camp_Load);
   procedure Put_Rack_Load (Ground : Vec3; Turn : Float; Kind : Castle.Caravan.Rack_Load;
                            Count : Positive := Positive'Last);
   --  One tied load of the unassembled rack or its spare tools, bottom
   --  centre at Ground, lengthwise along Turn. See Rack_Grip for the hands.
   procedure Put_Packs (Ground : Vec3; Turn : Float; Baggage, Cask : Boolean;
                       Left : Castle.Caravan.Stacks := Castle.Caravan.Full_Rack; Secured : Boolean := True;
                       Cargo : Castle.Caravan.Rack_Cargo := [others => True]);
   --  Left counts the baggage, Cargo what remains on the kit cart. Ropes,
   --  the cask, pot and fishing rods show only while Secured. The spares
   --  ride in the chest. It opens once the timber is off and leaves
   --  with the last of them.
   procedure Put_Saddle (Seat, Head_Bone : Castle.Poses.Frame; Rider : Castle.Poses.Frames;
                         Mounted, Lord : Boolean; Down : Float);
   --  Anchor.O is on the supporting face at seat height. +Y projects
   --  out along the timber arm, +X follows the wall, +Z points up.
   --  Seat centre 0.46 m out. With unit axes allow X +/-0.44 m,
   --  Y 0 .. 0.91 m and Z -0.69 .. 0.14 m for the rack and its tack.
   procedure Put_Stored_Saddle (Anchor : Castle.Poses.Frame; Lord : Boolean);
   Tent_Ridge_M : constant := 3.12;
   Pennon_Top_M : constant := 3.86;
   --  X along the ridge away from the fire, Y across the pallets.
   --  On the commons the feet and guy pegs follow the ground.
   procedure Put_Tent (Base : Castle.Poses.Frame; Width, Depth : Float; Mark : Positive;
                       Cleared : Boolean; Packed : Natural; Outside : Boolean := False;
                       Ground : access function (X, Y, Near_Z : Float) return Float := null;
                       Raising : Float := 1.0; Folding : Float := 0.0;
                       Rolled : Castle.Canvas.Bed_Rolls := [others => False]);

   procedure Put_Tub (Base : Castle.Poses.Frame; Opening : Float);
   --  A travelling meat tub on skids. Part its cover as the cook
   --  reaches in. The same cut passes to the hands on withdrawal.
   procedure Put_Meat_Rail (Base : Castle.Poses.Frame; Pounds : Natural; Unhook : Float);
   --  Forked poles and a short canvas fly over the tub. The serving
   --  joint hangs in the middle until its cord lifts with the cook's reach.
   function Hide return Castle.Figures.Look_Id;
   --  A deer hide folded flat, 40 x 30 x 5 cm.
   function Arrow return Castle.Figures.Look_Id;
   --  An arrow 70 cm long along the prop's Y, fletched at the back, the
   --  point at its origin's far end (Y + 35 cm).

   --  Tools.  Castle.Serfs carries them: stowed while their owner goes
   --  about, in the hand while it works with them.
   Axe_Head_M : constant := 0.48;   --  from the end of the haft to the middle of the head
   Axe_Bit_M : constant := 0.17;   --  the cutting edge in front of the eye
   function Axe return Castle.Figures.Look_Id;
   --  A felling axe 55 cm long along the prop's Z, the end of its haft at
   --  the origin, the head at the far end, its bit toward the prop's Y.
   --  Place it with Put_In.
   procedure Put_In (L : Castle.Figures.Look_Id; F : Castle.Poses.Frame);
   --  One prop in frame F this frame: its origin and its axes, which need
   --  not be upright.

   Bow_Brace_M : constant := 0.15;  --  the string behind the grip, at rest (about)
   Bow_Draw_M  : constant := 0.30;  --  the string drawn this far back is a full draw
   function Bow_Rest (Grip : Castle.Poses.Frame) return Vec3;
   --  Where the middle of the string is with the bow at rest.
   procedure Put_Bow (Grip : Castle.Poses.Frame; Held : Boolean := False; Nock : Vec3 := (0.0, 0.0, 0.0));
   --  The hunter's short bow, a little over a metre of curved stave and its
   --  string: the middle of its grip at Grip.O, its length along Grip.Z,
   --  its back toward Grip.Y, the string behind it (toward the archer).
   --  Each limb is four pieces on bones of their own, so the stave is a
   --  curve and can bend: Held, the middle of the string is at Nock, and
   --  the further that is behind where it rests, the more the limbs bend
   --  (a full draw at Bow_Draw_M).

   Quiver_Mouth_M : constant := 0.40;   --  from the quiver's foot to its mouth
   function Quiver return Castle.Figures.Look_Id;
   --  A hunter's belt quiver: a leather tube 40 cm long along the
   --  prop's Z, its foot at the origin, a darker band round its mouth and
   --  the fletched ends of four arrows standing out of it.  Place it with
   --  Put_In.

   --  The camp:
   function Seat return Castle.Figures.Look_Id;
   --  A seat log 1 m long and 35 cm thick, lying along X, its underside at
   --  the ground point.
   function Crossbar return Castle.Figures.Look_Id;
   --  Two forked posts 1.5 m apart along X and a bar across their tops at
   --  1.2 m, a hook hanging from its middle: the pot's, over the fire.

   function Crock return Castle.Figures.Look_Id;
   --  A lidded crock. Both ears run along local Y through the palms.

   function Pot (Full : Boolean) return Castle.Figures.Look_Id;
   --  The iron pot the band brought, 35 cm across and 30 cm deep, its
   --  bail up to the hook; its base at the ground point.  Full: stew in it.
   function Embers return Castle.Figures.Look_Id;
   --  The fire's bed: charred sticks and glowing coals, 45 cm across, low.
   function Ashes return Castle.Figures.Look_Id;
   --  The same bed with the fire out: the sticks charred, on grey ash.

   --  What a fire is drawn from (Castle.Fire), many at a time, each scaled
   --  (Put_Scaled): a cube Bit_M on a side, its foot at its origin.
   Bit_M : constant := 0.10;
   type Flame_Heat is range 1 .. 5;
   function Flame_Bit (Heat : Flame_Heat) return Castle.Figures.Look_Id;
   --  A piece of flame: 1 the pale yellow of the fire's heart, then gold,
   --  orange and red, 5 the dull red of a tip going out.  It glows (its box
   --  is drawn unlit and casts no shadow).
   type Smoke_Shade is range 1 .. 3;
   function Smoke_Bit (Shade : Smoke_Shade) return Castle.Figures.Look_Id;
   --  A puff of smoke: 1 grey, fresh off the fire, 3 pale, thinning.  Lit
   --  like anything else, half seen through, and it casts no shadow.

   --  The lord's cart (the colony stands its bed in the world as a slab of
   --  timber, 2 m by 1 m, its top 0.75 m over the ground: this is drawn
   --  round that).
   --  The pad is visible throughout the lift. In_Transfer leaves the
   --  vessel to the stockhand's pose until it rests on the bed.
   type Crock_State is (No_Crock, In_Transfer, On_Pad);
   --  Logs, hides and stones are counted individually. One bound
   --  sheaf, basket or sack represents one porter's trip.
   type Freight_Kind is (Fieldstones, Timber, Folded_Hides, Bundled_Straw, Berry_Load, Root_Load,
                         Apple_Load, Grain_Load, Garden_Load, Sowing_Load, Bread_Load, Bagged);
   subtype Sack_Load is Freight_Kind range Garden_Load .. Bagged;
   Sack_Half_M : constant := 3.5 * Castle.Bodies.Px;
   Sack_Half_Length : constant := 6.0 * Castle.Bodies.Px;
   Packed_Width : constant := 0.64;   --  a sack pressed into a cart row
   type Cart_Freight is array (Freight_Kind) of Natural;
   Empty_Bed : constant Cart_Freight := [others => 0];
   --  Destination of the last bundle of Kind, including that bundle
   --  in Freight. Clear_Z is the height to clear when passing the rail.
   type Bed_Place is record
      Rest : Castle.Poses.Frame;
      Clear_Z : Float;
   end record;
   --  Last_Tie is the fraction of a full sheaf in the final straw slot.
   function On_Bed (Ground : Vec3; Turn : Float; Freight : Cart_Freight; Kind : Freight_Kind;
                    Front_Full, Has_Pad : Boolean; Across : Vec3; Last_Tie : Float := 1.0) return Bed_Place
     with Pre => Freight (Kind) > 0;
   --  The last one to four stones can span two rows on the cart.
   type Stone_Places is array (Positive range <>) of Bed_Place;
   function Stones_On_Bed (Ground : Vec3; Turn : Float; Freight : Cart_Freight; Amount : Positive;
                           Front_Full, Has_Pad : Boolean; Across : Vec3; Last_Tie : Float := 1.0) return Stone_Places
     with Pre => Amount <= Natural'Min (4, Freight (Fieldstones));
   procedure Put_Cart (Ground : Vec3; Turn : Float; Sacks : Natural; Towed : Boolean := False; Roll : Float := 0.0;
                       Hitched : Boolean := False; Kit : Boolean := False; Meal : Crock_State := No_Crock;
                       Freight : Cart_Freight := Empty_Bed; Tied : Boolean := True; Moving : Boolean := False;
                       Last_Tie : Float := 1.0; Salt_In_Front : Boolean := False);
   --  A four-wheeled cart along Turn, its middle over Ground: boards over
   --  the bed and round it (their tops at 1.05 m), a post at each corner,
   --  two axles and four wheels under it, two shafts out of its front end
   --  resting on a prop, and Sacks sacks lying in it (six at most).  After
   --  Castle.Serfs.Submit, like Put.  Towed: its shafts held up, the prop
   --  they rest on not under them.  Roll: its wheels turned that far about
   --  their axles (radians; as far as it has gone over Wheel_Hub_M: John,
   --  2026-11-17, "Add cart wheel animations").
   --  Hitched (the arrival, 2026-11-25): a horse in its shafts; the shafts are not drawn here but by
   --  whoever draws the horse, from Shaft_Root to the horse's sides (Put_Stretched, Shaft), and no bar
   --  across them and no prop.  Kit: the kit cart's load in it (a chest, a bundle of tools in sacking,
   --  the camp's pot and two buckets: the opening jobs' kit his design document sends with the band,
   --  none of which is a thing in the stores yet) in the place of the sacks; with Sacks, and Kit_With_Loads,
   --  the kit packed at the front of the bed (the chest against its left side, the bundle on it, the pot and
   --  the buckets, one in the other, against its right) and the sacks behind it, three across the bed and
   --  three on those. With Freight, Sacks counts only the original
   --  salt. The cargo takes the open part of the bed. Tied secures
   --  stacks above the boards with two lengths of rope.
   function Shaft_Root (Ground : Vec3; Turn : Float; Left : Boolean) return Vec3;
   --  Where a shaft leaves the cart's front end, on its left or right.
   function Shaft return Castle.Figures.Look_Id;
   function Shaft_Handle return Castle.Figures.Look_Id;
   --  A shaft, 7 cm square and a metre long along the prop's Z from its origin: Put_Stretched.
   function Lead_Rope return Castle.Figures.Look_Id;
   procedure Put_Tether (Post, Halter : Vec3; Turn, Ground_Z : Float);
   --  A rope 3 cm thick, a metre long along the prop's Z from its origin: Put_Stretched.
   procedure Put_Stretched (L : Castle.Figures.Look_Id; From, To : Vec3);
   --  A prop made a metre long along its Z (Shaft, Lead_Rope) drawn From To, as long as that is.
   Cart_Axle_M  : constant := 0.65;     --  the axles are this far before and behind its middle,
   Cart_Track_M : constant := 0.62;     --  the wheels this far either side of it,
   Cart_Side_M  : constant := 1.05;     --  height of the long side boards over the ground
   Cart_Bed_M   : constant := 0.77;     --  and its bed's top this far over the ground
   Wheel_Hub_M  : constant := 0.45;     --  a wheel's hub over the ground
   function Wheel return Castle.Figures.Look_Id;
   --  A cart wheel 90 cm across and 10 cm thick, standing on the ground
   --  point in the plane of the prop's X and Z: an iron tyre, wooden
   --  felloes, eight spokes and a hub.
   function Door_Leaf (Mirrored : Boolean := False) return Castle.Figures.Look_Id;
   --  A door's leaf, 1 m wide and 2 m tall, of upright planks 6 cm thick:
   --  its hinge edge at the prop's ground point, the leaf along its X; iron
   --  straps and a latch on its -Y side (the outside), two ledges on the
   --  other.  Mirrored: the straps on +Y and the ledges on -Y (a leaf hung
   --  from the other jamb).  A doorway 2 m wide has two.
   function Stable_Leaf (Mirrored : Boolean := False) return Castle.Figures.Look_Id;
   --  The leaf of the stable's entrance, 1.5 m wide and 2.25 m tall (John,
   --  2026-11-27: "the stable needs a leaf at it's entrance too"): made as
   --  Door_Leaf is and hung the same way, with three ledges inside and a
   --  brace painted between them, rising from the hinge's side; two straps
   --  two thirds of its width and a latch by its free edge outside.
   function Gate_Leaf (Mirrored : Boolean := False) return Castle.Figures.Look_Id;
   --  A gateway's leaf, 1 m wide and 1 m tall: three stiles and three rails
   --  (on its -Y side; Mirrored: on +Y), its hinge edge at the prop's ground
   --  point, the leaf along its X.  A gateway 2 m wide has two.
   --  Pieces of a stockyard drawn as its design has them rather than as its
   --  blocks are laid (Castle.Colony.Yard_Pieces; 2026-11-20).  Each is a
   --  block thick and a metre long or square, painted as the block it stands
   --  for is (its colour, its texels a block's: 5 cm), and is put in a frame
   --  whose axes stretch it to its length (Put_In).
   function Rail (Plank : Boolean := False) return Castle.Figures.Look_Id;
   --  A rail of timber (Plank: a plank, as over a gateway) from the origin
   --  a metre along X, its middle on the X axis: 25 cm square across.
   function Thatch_Tile return Castle.Figures.Look_Id;
   --  A covering's roof of straw smoothed, 20 cm thick: from the origin 3 m
   --  along X (along its courses) and 2.1 m along Z (down its slope), its
   --  top at Y = 0 and its thickness toward -Y; its edges square (a rounded
   --  edge is laid along them: Thatch_Roll).  Put in a frame whose X, Y and
   --  Z are its length, its top's normal and its slope, each as long as it
   --  is to be (a frame turned inside out draws its insides).
   function Thatch_Roll (Inner : Boolean := False) return Castle.Figures.Look_Id;
   --  The rounded edge of such a roof, a metre of it along X from the
   --  origin, its middle on the X axis, 30 cm across: laid along a roof's
   --  edges ("rounded edges around the peremeter").
   --
   --  Cover_Thatch (John, 2026-11-20: "connect the rounded edges together
   --  along the length, and texture the roof of the outdoor storage the same
   --  as all the other roofs, that is the defult for all thatch roofs").
   --  The mats and rolls bend with the same waves as the workshop
   --  roofs. Keep the underside seated and dress the top by place.
   --  The roof's texels are the land's own for a block of thatch
   --  (Castle.Textures: the same picture every other thatch roof is drawn
   --  with, a variant a block, a dark line where one course overlaps the
   --  next), and a piece of the rounded edge reaches Roll_Lap_M past each
   --  end of its metre, so that laid end to end the pieces run into one
   --  another and the edge is one roll from corner to corner.  Two of the
   --  same width lapped so would show now one and now the other where they
   --  lie in each other, so every second piece is Inner: half a centimetre
   --  narrower, and hidden wherever its neighbour is whole.  At a corner the
   --  two edges' last pieces end in one rounded knuckle.  False (the game's
   --  --no-cover-thatch): as it was drawn before (texels of its own, a
   --  metre of edge at a time; Inner the same look).  Set before a covering
   --  is first drawn.
   Cover_Thatch : Boolean := True;
   Roll_Lap_M   : constant := 0.15;
   procedure Set_Texel_Seed (Seed : Castle.Hash.U64);
   --  The seed the land's texels are made from (the world's: Castle.Render
   --  makes them from it), told before a covering is first drawn; 1 until
   --  told.
   function Window_Trim (Tall : Boolean) return Castle.Figures.Look_Id;
   --  The trim round a window half a metre wide (Tall: 75 cm high, else 50):
   --  a strip of plank Trim_W wide up each side of the opening and across
   --  its top, none under it, lying on the wall's face on the prop's -Y
   --  side (a wall a block thick, its middle on the prop's X axis); the
   --  opening's lower corner at the prop's ground point, the opening along
   --  its X.
   Trim_W : constant := 1.6;      --  pixels: 8 cm ("the first fraction of blocks around the window")
   procedure Put_Pouch (Rim, Palm : Castle.Poses.Frame; Grain : Boolean; Progress : Float);
   type Field_Tag is (Uncoloured, Garden, Corn, Meadow);
   procedure Put_Field_Peg (Base : Castle.Poses.Frame; Tag : Field_Tag);
   --  Distance to the closest part of the strip, including its ends.
   function Field_Range_2 (S : Castle.Arable.Strip; Focus : Vec3) return Float;
   type Field_Plot is record
      Land : Castle.Arable.Strip;
      Near : Boolean;
   end record;
   type Field_List is array (Positive range <>) of Field_Plot;
   --  Submit the visible strips together so each gets its share of the frame.
   procedure Put_Fields
     (Plots : Field_List; Day : Natural;
      Floor : not null access function (At_P : Vec3) return Float);
   type Hay_Place is (Windrow, Dry_Grass, In_Store, Under_Cap);
   procedure Put_Hay (Base : Castle.Poses.Frame; Where : Hay_Place; Count : Positive);
   subtype Seed_Load is Sack_Load range Garden_Load .. Sowing_Load;
   procedure Put_Seed_Sacks
     (Base : Castle.Poses.Frame; Kind : Seed_Load; Count, Per_Sack : Positive; On_Farm : Boolean);
   --  Two sacks abreast on a woven hurdle. An upright tally marks
   --  seed set aside for the fields.
   function Sack (Kind : Sack_Load := Bagged) return Castle.Figures.Look_Id;
   --  A sack of salt, 60 x 35 x 25 cm, lying along X, tied at one end; its
   --  underside at the ground point.
   --  The stable's trough drawn as a feeding trough (John, 2026-11-27: "We need to fix the bowl that they
   --  eat from, make it a bit larger and shaped better"): boards round the crate of plank blocks the
   --  colony stands in the pen (a bed Trough_Bed_Long_M along its wall, Trough_Bed_Deep_M out from it,
   --  two blocks high), as the cart is drawn round its bed.  A board over the crate's top, a board
   --  against the wall, one at each end and one on the pen's side, standing Trough_Rim_M over the
   --  bed, the pen's side out past the crate on two legs: the hollow between them is Trough_In_M
   --  wide from Trough_In_Y (its middle, out from the crate's), and the straw lies in it.  Outside it is
   --  as long as the crate, 0.63 m out from the wall and 0.75 m high (first values: the crate is 1.0 m,
   --  0.5 m and 0.5 m; nothing of it is drawn past the crate's ends, where the doorway and the first
   --  stall open).  The prop's origin is the middle of the crate's top, its X along the wall, its +Y
   --  out from it into the pen: Put_In, in a frame whose X and Y are stretched where the bed is not
   --  the size it is made for.
   Trough_Bed_Long_M : constant := 1.0;
   Trough_Bed_Deep_M : constant := 0.5;
   Trough_Rim_M      : constant := 0.25;
   Trough_In_M       : constant := 0.52;
   Trough_In_Y       : constant := 0.06;
   function Trough return Castle.Figures.Look_Id;

   Crate_Tall : constant := 0.35;    --  m: what a crate stood on another is lifted by
   function Crate return Castle.Figures.Look_Id;
   --  A crate of boards, 50 x 40 x 35 cm, shut, standing on the ground point: what made goods with no
   --  model of their own are shown in (Castle.Goods; the mapping and the crate are Claude's, 2026-12-09).

   Barrel_Tall : constant := 0.8;    --  m: what a barrel stood on another is lifted by
   function Barrel (Water : Boolean) return Castle.Figures.Look_Id;
   --  A barrel 55 cm across and 80 cm tall, of staves with three iron
   --  hoops, standing on the ground point: shut with a lid (meat packed in
   --  salt), or open and full of water.
   function Shelf return Castle.Figures.Look_Id;
   --  A metre of shelving against a wall: four posts 1.5 m tall and three
   --  boards 40 cm deep, at 20, 70 and 120 cm.  Along the prop's X, its
   --  back on the ground point's line, its front toward +Y.
   Shelf_Boards : constant array (1 .. 3) of Float := [0.25, 0.75, 1.25];   --  each board's top, metres

   function Ladder (Rails_Only : Boolean := False) return Castle.Figures.Look_Id;
   function Loose_Rung return Castle.Figures.Look_Id;
   function Rung_Rest return Castle.Figures.Look_Id;
   function Rung_Tray return Castle.Figures.Look_Id;
   --  A ladder 3.4 m long and 40 cm wide lying along the prop's X, its
   --  middle at the origin: two rails and ten rungs.
   type Ladder_Seat is record
      Top : Vec3;
      Brace : Float := 0.0;   --  distance along each rail to the spacers
   end record;
   --  The survey aims at the eave block centre. Set the ladder
   --  outside the visible straw, keeping its work rung and foot.
   function Seat_Ladder (Foot, Survey, Outward : Vec3; Eave_Z : Float) return Ladder_Seat;
   procedure Put_Ladder (Foot, Top : Vec3; Staged : Boolean := False; Brace : Float := 0.0);
   --  One leaning from Foot, on the ground, against Top (an eave): it
   --  stands out past Top by what is left of its length. Fit the
   --  trestle brackets and working planks only at a building site.
   function Ladder_Rung (Foot, Top : Vec3; Number : Natural := 0; Grip : Boolean := False) return Castle.Poses.Frame;
   --  Centre for a grip, upper outer edge for a toe. Zero selects
   --  the working height, one the bottom rung.
   procedure Put_Ladder_Stood (Ground : Vec3; Turn : Float; Nth : Positive := 1);
   --  One put by in a stockpile's place: stood all but upright against a
   --  pole, the two an A 80 cm across along Turn over the middle of the
   --  place (lying, its 3.4 m ran through the goods of the places beside
   --  it).  Nth: a second in the same place leans beside the first.

   procedure Show_Scaffold (S : Castle.Construction.Scaffold; Opening : Float := 1.0;
                            Wing : Castle.Construction.Scaffold_Side := 0);
   --  A free-standing bay on the builder's approach to a daub panel.
   --  Base and Forward are already turned into world space.
   --  Run from zero to one to set down, open and pin it. Reverse to pack.
   --  A signed wing extends from the climbing end along Scaffold_Across.

   procedure Put (L : Castle.Figures.Look_Id; Ground : Vec3; Turn : Float);
   --  One prop standing on Ground this frame, turned Turn radians.  After
   --  Castle.Serfs.Submit (which begins the frame's figures).
   procedure Put_Scaled (L : Castle.Figures.Look_Id; Ground : Vec3; Turn : Float; Wide, Tall, Lean_X : Float);
   --  The same, stretched Wide across and Tall up, its top leaned Lean_X
   --  (metres per metre of height) along its X: flames.

end Castle.Props;
