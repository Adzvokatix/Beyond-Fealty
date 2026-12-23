with Ada.Command_Line;      use Ada.Command_Line;
with Ada.Containers.Ordered_Maps;
with Ada.Directories;
with Ada.Unchecked_Deallocation;
with Interfaces;
with Castle.Currents;
with Castle.Fields;
with Castle.Mesher;
with Ada.Real_Time;         use Ada.Real_Time;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;           use Ada.Text_IO;
with Interfaces.C;          use Interfaces.C;
with System.Multiprocessors;
with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Castle.Lod;
with Castle.Blocks;         use Castle.Blocks;
with Castle.Camera;
with Castle.Edits;
with Castle.Falls;
with Castle.Math;           use Castle.Math;
with Castle.Noise;
with Castle.Saves;
with Castle.Water;
with Castle.World_Blocks;
with Castle.Climate;
with Castle.Dims;           use Castle.Dims;
with Castle.GLFW;           use Castle.GLFW;
with Castle.Hash;           use Castle.Hash;
with Castle.Input;
with Castle.Maps;           use Castle.Maps;
with Castle.Platform;
with Castle.Render;
with Castle.Render.Hovel_Turn;
with Castle.Views;
with Castle.Streaming;
use type Castle.Streaming.Result_Access;
with Castle.Worldgen;
with Castle.UI;
with Castle.HUD;
use type Castle.HUD.Tool_Mode;
with Castle.Serfs;
with Castle.Construction;
with Castle.Equipment;
with Castle.Workrooms;
with Castle.Wrights;
with Castle.Hand_Tools;
with Castle.Animals;
with Castle.Deer;
with Castle.Goods;
with Castle.Horses;
with Castle.Poses;
with Castle.Pallets;
with Castle.Buildings;
with Castle.Colony;
with Castle.Job_Ladder;
with Castle.Arable;
with Castle.Grading;
with Castle.Scenario;
with Castle.Actions;
with Castle.Pick;
with Ada.Strings;
with Ada.Strings.Fixed;
with Castle.Herds;
with Castle.Deer_Sight;
with Castle.Birds;
with Castle.Fisher_Huts;
with Castle.Hut_Fittings;
with Castle.Fishing_Banks;
with Castle.Fishing_Grounds;
with Castle.Fishing_Tackle;
with Castle.Angling;
with Castle.Angling_Geometry;
with Castle.Fish_Stock;
with Castle.Flora;
with Castle.Piles.Put;
with Castle.Props;
with Castle.Cloth;
with Castle.Caravan;
with Castle.Rack_Delivery;
with Castle.Rack_Delivery.Hinge;
with Castle.Canvas;
with Castle.Riding;
with Castle.Cutaway;
with Castle.Doors;
with Castle.Fire;
with Castle.Figures;
with Castle.Text;
with Castle.Settings;
use type Castle.Saves.Blob_Access;
with Castle.Nav;
with Castle.Geology;
with Castle.Marks;
with Castle.Snow_Trails.Footsteps;
with Castle.Snow_Trails.Renderer;
with Castle.Zone_Marks;
with Castle.Bodies;
with Castle.Bodies.Voxels;

--  Castle Game: world, window, camera and streaming view.
--
--    castle_game [--seed N] [--at X Y] [--view METRES] [--size W H]
--                [--long-lod] [--no-full-trees]
--                [--workers N] [--novsync] [--frames N --shot FILE.png]
--                [--cam YAW PITCH DIST] [--pan DX DY] [--msaa N] [--time HOUR] [--light-hour H] [--noshadows] [--noreflect]
--                [--flatclouds] [--mist AMOUNT] [--nomist] [--wet AMOUNT] [--nowet] [--lights N]
--                [--moon PHASE] [--nostars]
--                [--clouds COVER] [--day D] [--timescale H] [--weather KIND] [--snow M]
--                [--hud help,survey,debug,place|none] [--uiscale S] [--settings FILE] [--mouse X Y]
--
--  The clock runs at --timescale game hours per real second (a game minute
--  a second by default); [ and ] scrub hours, comma and period scrub days.
--  --weather forces clear, cloudy, rain, snow or storm; --snow forces the
--  snow depth (m).  Both only change what you see, not the climate.
--
--  --frames renders until the view has streamed in and at least N frames
--  have passed, saves a screenshot and exits (benchmarks, headless checks).
--  --pan moves the camera by (DX, DY) metres once the view has filled, so
--  a headless run also exercises unloading and re-streaming.
--
--  --hud opens panels at the start (F1 help, F2 survey, F3 debug; none
--  hides them all, as F4 does; stores, camp or orders opens that tab of the
--  band panel); --uiscale fixes the interface's scale (2, or 2.5: steps of
--  a quarter; F10 and F11 change it as you play, and that is remembered in
--  saves/settings.txt, or the file --settings names: a scripted run reads
--  no settings unless it is given that); --mouse puts the cursor at a
--  pixel, for headless shots of what hovering shows.
--
--  --pointer "FRAME:COMMAND, ..." drives the cursor in a scripted run
--  (--frames, --record take no real input): at each frame, counted from
--  the first with a colony on loaded ground, one of
--    move X Y      glide to a pixel          rel DX DY   glide that far from where it is aimed
--    member I      glide to member I of the band, and keep on them
--    deer K        the same for deer K       ground X Y  the ground at X, Y (metres)
--    click  rclick  wheel N  esc
--    play          leave a live preview until the player moves the mouse
--  An arrow is drawn where it is.
procedure Castle_Game is

   Seed      : U64 := 1;
   Start_X   : Float := 1_184.0;
   Start_Y   : Float := 1_088.0;
   View_M    : Float := 160.0;
   Width     : Positive := 1_600;
   Height    : Positive := 900;
   Workers   : Positive :=
     Positive'Max (1, Integer (System.Multiprocessors.Number_Of_CPUs) - 1);
   Vsync     : Boolean := True;
   Frames    : Natural := 0;
   Shot      : Unbounded_String := To_Unbounded_String ("screenshot.png");
   Cam_Set   : Boolean := False;
   At_Set    : Boolean := False;             --  --at given: it stands after a --load too
   Cam_Yaw, Cam_Pitch, Cam_Dist : Float := 0.0;
   Aim_Height : Float := 0.0;
   Pan_X, Pan_Y : Float := 0.0;
   Pan_Back  : Boolean := False;             --  --pan-back: once there and the view filled, glide back again
   Pan_Home  : Boolean := False;             --  (it has turned for home)
   MSAA      : Natural := 4;
   Day_Set : Boolean := False;
   Start_Day : Float := 20.0;                --  day of the 60-day year at the start
   Start_Hour : Float := 15.0;
   Light_Hour : Float := -1.0;   --  inspect night work by daylight without advancing the colony
   Clock_Add  : Float := 0.0;      --  --clock-add H: a loaded save's clock moved on H hours, the colony left as saved
                                   --  (for a still of sleepers by daylight; what the time keys do: nothing measured)
   Time_Scale : Long_Float := 1.0 / 60.0;    --  game hours per real second: a game minute a second
   Game_Clock : Castle.Climate.Game_Hours := 0.0;
   Climate   : Castle.Climate.State;
   Forced    : Unbounded_String;             --  --weather: clear, cloudy, rain, snow, storm
   Forced_Snow : Float := -1.0;              --  --snow: metres everywhere
   Forced_Mist : Float := -1.0;              --  --mist: how much, 0 .. 1
   Forced_Wet  : Float := -1.0;              --  --wet: how wet the ground is, 0 .. 1
   Forced_Moon : Float := -1.0;              --  --moon: its phase, 0 new .. 0.5 full .. 1
   Test_Lights : Natural := 0;               --  --lights: fires scattered round the start, for looking and costing
   Hitch_Ms    : Float := 0.0;
   --  --hitch MS: a frame that takes the CPU longer than this says where the
   --  time went (the streaming, the colony's steps, the figures, the drawing).
   Panned    : Boolean := False;
   Load_Path : Unbounded_String;             --  --load: a save to start from
   Save_Path : Unbounded_String;             --  --save: write a save when --frames or --record ends
   Quick_Path : constant String := "saves/quicksave.castle";
   Dig_Boxes : array (1 .. 8, 1 .. 6) of Float := [others => [others => 0.0]];   --  --dig: metres (repeatable)
   Dig_Count : Natural := 0;
   Pour_Of   : array (1 .. 8) of Float := [others => 0.0];   --  --puddle: metres poured into the box instead
   Dig_Set   : Boolean := False;
   Dig_Late  : Boolean := False;             --  --late: dig once the view is loaded, as a click would
   Fill_Box  : array (1 .. 6) of Float := [others => 0.0];  --  --fill: metres, filled with planks once loaded
   Fill_Set  : Boolean := False;
   Sim_Ticks : Natural := 0;                 --  --simticks: water ticks run at once after the scripted edits
   Water_Clock : Float := 0.0;               --  real seconds owed to the water simulation
   Frame_Seconds : Float := 0.0;             --  real time this frame covers
   Flame_T       : Float := 0.0;             --  seconds the flames have flickered (drawn time, not the colony's)
   Sky_T         : Long_Float := 0.0;
   Drawn_Still   : Boolean := False;        --  --drawn-still: clouds, ripples and flames do not move
   --  Seconds the clouds have drifted, the water rippled and the rain
   --  fallen: drawn time too, so a recording steps it a thirtieth of a
   --  second a frame (it was the wall clock, and a recording's clouds went
   --  by at whatever pace the machine wrote its frames).
   Wind_Now      : Vec3 := (0.0, 0.0, 0.0);  --  the wind this frame (m/s): flames lean on it, smoke goes with it
   Step_Seconds  : Float := 0.0;             --  game time it moves on, before the speed: the
                                             --  frame's time, 0.1 s at most; a 30th in --record
   Water_Ticks : Natural := 0;               --  ticks run in real time (reported by --frames runs)
   Cap_Told    : Boolean := False;
   Rebuilding : Natural := 0;                --  edit rebuilds queued or running

   --  Editing (developer tools until the colony gives the orders).
   Tools     : Castle.HUD.Tool_State;
   Brush     : Positive renames Tools.Brush;   --  blocks: 1 (25 cm), 4 (1 m), 8 (2 m)
   Palette   : Castle.HUD.Palette_Array renames Castle.HUD.Palette;
   Pick      : Positive renames Tools.Pick;

   --  The interface: which panels show, the scale (0: from the window),
   --  and for headless shots a cursor fixed at a pixel (--mouse X Y).
   Show      : Castle.HUD.Shown;
   UI_Scale  : Float := 0.0;
   UI_Given  : Boolean := False;             --  --uiscale: it is not taken from the settings then
   Settings_Path  : Unbounded_String := To_Unbounded_String ("saves/settings.txt");
   Settings_Given : Boolean := False;        --  --settings: read even by a scripted run
   Mouse_Set : Boolean := False;
   Mouse_PX, Mouse_PY : Float := 0.0;
   Hud_Stats : Castle.HUD.Stats;
   Cursor_Hit : Castle.World_Blocks.Hit;

   --  People to look at until the colony brings its own: --lineup N stands
   --  N generated serfs in a row at the start; --walk X0 Y0 X1 Y1 sends one
   --  walking there and back (repeatable); --follow keeps the camera on the
   --  first; --record DIR N writes N frames, a thirtieth of a second apart,
   --  once they are out (for looking at motion headless).
   Lineup_N    : Natural := 0;
   Lineup_Turn : Float := 0.0;      --  --lineup-turn: the row turned this far from facing the camera (rad)
   Lineup_Each : Float := 0.0;      --  --lineup-each: each of the row turned this far where it stands
   Lineup_Does : Castle.Serfs.Motion_Kind := Castle.Serfs.Stand;   --  --lineup-does: what the row is doing
   Lineup_Posed : Boolean := False;
   --  --lineup-carries: what each of the row carries (a load is drawn only in a colony else): a
   --  log, a sheaf, a sack or a ladder on the shoulder, a bucket in each hand, a deer across the
   --  shoulders (every class in turn)
   type Lineup_Load is (Nothing, Log, Sheaf, Sack, Ladder, Buckets, Deer, Bowl);
   function Grip_Half (L : Lineup_Load) return Float is
     (case L is
         when Log   => Castle.Props.Log_Half_M,
         when Sheaf => Castle.Props.Sheaf_Half_M,
         when Sack  => Castle.Props.Sack_Half_M,
         when others => 0.0);
   Lineup_Carries : Lineup_Load := Nothing;
   Lineup_Stack : Natural range 0 .. 120 := 0;
   Lineup_Straw : Natural := 0;
   Lineup_Time : Float := 0.0;
   --  A kind with no model of its own (Castle.Goods.Own_Look: none of today's) is drawn as its row's
   --  stand-in, a sack, a barrel or a crate: where it lies a stand-in to a load, and one on the shoulder
   --  of whoever carries it.
   function Stand_In_Look (K : Castle.Colony.Item_Kind) return Castle.Figures.Look_Id is
     (case Castle.Goods.Shown_As (K) is
         when Castle.Goods.Barrel => Castle.Props.Barrel (Water => False),
         when Castle.Goods.Crate  => Castle.Props.Crate,
         when Castle.Goods.Sack | Castle.Goods.No_Stand_In => Castle.Props.Sack);
   Walk_N      : Natural := 0;
   Walks       : array (1 .. 8, 1 .. 4) of Float := [others => [others => 0.0]];
   Follow      : Boolean := False;
   Serfs_Out   : Boolean := False;
   --  Deer to look at: --deer N stands N in a row (every class in turn, some
   --  grazing, some alert); --deer-walk X0 Y0 X1 Y1 SPEED sends one there and
   --  back (repeatable; SPEED in m/s picks the gait); --follow-deer keeps the
   --  camera on the first.
   Deer_N      : Natural := 0;
   Deer_Walk_N : Natural := 0;
   Deer_Walks  : array (1 .. 8, 1 .. 5) of Float := [others => [others => 0.0]];
   Follow_Deer : Boolean := False;
   --  Horses to look at: --horses N stands N in a row behind the serfs' lineup, every coat in turn
   --  (Castle.Horses), facing along the row; --horses-back M puts the row M metres further from the eye.
   Horses_N    : Natural := 0;
   Horses_Back : Float := 2.5;
   Birds_On   : Boolean := True;
   Bird_Stats : Boolean := False;
   Deer_Stats  : Boolean := False;     --  --deer-stats: at the end, how far apart the deer's hips and withers were drawn
   Record_Dir  : Unbounded_String;
   Record_N    : Natural := 0;
   Recorded    : Natural := 0;
   Force_Winter : Boolean := False;
   Show_Routes : Boolean := False;   --  F6, --paths: the serfs' routes over the ground
   Store_Note_Seen : Natural := 0;   --  (the storehouse note last said)
   Show_Map    : Boolean := False;   --  F7, --navmap: the walking map round the camera
   Show_Wells  : Boolean := False;   --  F8, --wellmap: the aquifer heat map round the camera

   --  The colony (Castle.Colony): each member drawn by a serf of Castle.Serfs.
   Serf_Of      : array (1 .. Castle.Colony.Max_Members) of Natural := [others => 0];
   --  A horse's lead is drawn, its leader's arm held back for it and its head brought up from its grazing
   --  only once its leader has it by the halter (John, 2026-11-27: "the reins also attached to the serf the
   --  moment they decide to go get the horses so the reins stretch accross the map, that needs to be
   --  fixed"): Castle.Colony.Horse_In_Hand, where the three had asked Leading_Horse and Led_By, which are
   --  true from the moment the errand is given, the leader still twenty metres off.  Drawn only.
   --  --no-lead-in-hand: from the moment its leader sets out, as before.
   Lead_In_Hand : Boolean := True;
   --  A shovel only in the hands of one who moves earth (John, 2026-12-05: "serfs use shovels to build the
   --  stables"): not of one laying the stable's timber, daub and thatch (Castle.Colony.Shovelling).
   --  --no-earth-shovels: at every bout at the stable, as before.
   Earth_Shovels : Boolean := True;
   function Lead_Of (I : Positive) return Natural is
     (if Lead_In_Hand then Castle.Colony.Horse_In_Hand (I) else Castle.Colony.Leading_Horse (I));
   --  Member I has a cart's shafts in its hands: one in tow by it with no horse in them (the lord's cart pulled to
   --  a stockpile; any cart its leader swings round by its shafts, turning it about by hand: the colony's spec,
   --  "Turned about by hand")
   Shaft_Grips : Boolean := True;
   Crock_Poses : Boolean := True;
   Cart_Cargo : Boolean := True;
   Pile_Poses : Boolean := True;
   Pile_Load : array (1 .. Castle.Colony.Max_Members) of Castle.Colony.Pile_Transfer;
   Rack_Poses : Boolean := True;
   Rack_Log : array (1 .. Castle.Colony.Max_Members) of Castle.Colony.Rack_Transfer;
   Rail_Poses : Boolean := True;
   Rail : array (1 .. Castle.Colony.Max_Members) of Castle.Colony.Rail_View;
   function Hand_Cart (I : Positive) return Natural is
   begin
      for K in 1 .. Castle.Colony.Cart_Count loop
         declare
            C : constant Castle.Colony.Cart_View := Castle.Colony.Cart_Of (K);
         begin
            if C.Towed and then C.By = I and then C.Horse = 0 then
               return K;
            end if;
         end;
      end loop;
      return 0;
   end Hand_Cart;
   Outfit_Shown : array (1 .. Castle.Colony.Max_Members) of Castle.Bodies.Outfit;
   --  Cloaks of cloth (John, 2026-11-13: "can we have the cloaks be dynamic cloth, that they wear at the
   --  start, then take off when they make their bed, and then draped over them when they sleep"; an
   --  experiment: --no-cloth is the cloaks as they were)
   Cloth_On : Boolean := True;
   Cloak_Fit : Boolean := True;        --  a sleeper's cloak lies over all it is dressed in (Dressed; --no-cloak-fit:
                                       --  over the ten capsules a worn one is kept off, as it was)
   type Cloak_Is is (Not_Yet, Worn, Off, Over);   --  on its back; lying where it was put down; over its sleeper
   Cloak_Cloth : array (1 .. Castle.Colony.Max_Members) of Castle.Cloth.Cloth_Id := [others => 0];
   Cloak_State : array (1 .. Castle.Colony.Max_Members) of Cloak_Is := [others => Not_Yet];
   Cloak_Pin   : array (1 .. Castle.Colony.Max_Members) of Vec3 := [others => (0.0, 0.0, 0.0)];
   Cloak_Hips  : array (1 .. Castle.Colony.Max_Members) of Vec3 := [others => (0.0, 0.0, 0.0)];   --  a frame ago,
   Cloak_Still : array (1 .. Castle.Colony.Max_Members) of Natural := [others => 0];       --  frames held still,
   Cloak_Laid  : array (1 .. Castle.Colony.Max_Members) of Vec3 := [others => (0.0, 0.0, 0.0)];   --  laid over here
   Still_Frames : constant := 10;     --  a sleeper's body this many frames still before its cloak is laid over it
   --  The herds (Castle.Herds): each live deer drawn by an animal of Castle.Animals.
   type Deer_Pictures is array (1 .. Castle.Deer_Sight.Max_View) of Natural;
   Deer_Anim    : Deer_Pictures := [others => 0];
   Deer_Key     : array (Deer_Anim'Range) of U64 := [others => 0];
   Last_Speed   : Positive := 1;

   --  The pointer: the cursor's pixel, its clicks and the wheel, from the
   --  mouse or, in a scripted run, from --pointer; and what its ray is on.
   Ptr_X, Ptr_Y : Float := 0.0;
   Ptr_Click, Ptr_RClick, Ptr_Held, Ptr_Esc : Boolean := False;
   Ptr_Wheel    : Float := 0.0;
   Under        : Castle.Pick.Thing;
   Notes_Told   : Natural := 0;       --  the interface's notes put in the log so far

   type Script_Kind is (Move, Rel, To_Member, To_Deer, To_Ground, Click, RClick, Wheel, Esc, Tool, Eye_On, Turn_Held, Hand_Over);
   type Script_Event is record
      Frame : Natural := 0;
      Kind  : Script_Kind := Move;
      A, B  : Float := 0.0;
   end record;
   Script       : array (1 .. 128) of Script_Event;
   Script_N     : Natural := 0;
   Script_At    : Positive := 1;      --  the next event
   Script_Frame : Natural := 0;       --  frames with a colony on loaded ground
   Await_Mouse  : Boolean := False;
   Rest_X, Rest_Y : Float := 0.0;
   type Aim_Kind is (At_Pixel, At_Member, At_Deer, At_Ground);
   Aim          : Aim_Kind := At_Pixel;
   Aim_X, Aim_Y : Float := 0.0;       --  the pixel, or the ground point (metres)
   Aim_I        : Natural := 0;
   Tgt_X, Tgt_Y : Float := 0.0;       --  the pixel it is gliding to
   --  a colony set up from the command line (--stake, --path, --stockpile, --gatherers)
   Scn             : Castle.Scenario.Setup;
   Log_Hours       : Float := 0.0;      --  --log-hours H: a line on the band's food every H game hours
   Deaths_Told     : Natural := 0;
   Told_Dead       : array (1 .. Castle.Colony.Max_Members) of Boolean := [others => False];
   Logged_At       : Long_Float := -1.0;
   Float_Window    : Boolean := False;   --  --float: a fixed-size window (Sway floats it at --size)
   Colony_Scripted : Boolean := False;
   type Stack_Pair is record
      CX, CY : Integer := 0;
   end record;
   Dirty   : array (1 .. 512) of Stack_Pair;   --  stacks the colony's edits touched this frame
   Dirty_N : Natural := 0;

   Upload_Budget  : constant := 48;          --  meshes taken per frame
   Arena_Quads    : constant := 32 * 1024 * 1024;   --  256 MB of quads

   type Stack_State is (None, Requested, Loaded);
   type State_Grid is array (0 .. Chunks_XY - 1, 0 .. Chunks_XY - 1) of Stack_State;
   type State_Grid_Access is access State_Grid;
   States    : constant State_Grid_Access := new State_Grid'(others => [others => None]);
   In_Flight : Natural := 0;

   --  Loaded stacks with a rebuild queued after edits.
   type Flag_Grid is array (0 .. Chunks_XY - 1, 0 .. Chunks_XY - 1) of Boolean;
   type Flag_Grid_Access is access Flag_Grid;
   Pending   : constant Flag_Grid_Access := new Flag_Grid'(others => [others => False]);
   --  A tree may reach this stack from a cut beyond its one-block
   --  edit rim. Retry a mesh already in flight when that happened.
   Crown_Retry : constant Flag_Grid_Access := new Flag_Grid'(others => [others => False]);

   --  Every stack that is requested or loaded, so unloading never depends
   --  on how far the camera moved in one frame.
   type Coord is record
      CX, CY : Integer := 0;
   end record;
   Max_Active : constant := 16_384;
   Active     : array (1 .. Max_Active) of Coord;
   Active_N   : Natural := 0;

   procedure Activate (Cx, Cy : Integer) is
   begin
      Active_N := Active_N + 1;
      Active (Active_N) := (Cx, Cy);
   end Activate;

   --  The whole map held (John, 2026-11-14: "can make the whole map solid
   --  and stream only the mesh?", and "ok build it with the whole map solid").
   --  Every stack's blocks and its ground summary are kept from soon after
   --  the start (Castle.World_Blocks: what the simulation reads); the view
   --  streams the meshes alone.  States above is the mesh's: None is a stack
   --  that is not drawn, held or not.  A stack out of view is asked for
   --  without a mesh, a few hundred out at a time, behind everything the view
   --  asks; one that leaves the view gives up its mesh and what is drawn of
   --  its water and keeps its blocks.  A held stack whose edits have moved
   --  since it was kept (a load; an edit across its edge) is asked for
   --  again: Hold_More looks the map over all the time, a little a frame.
   --  --no-whole-map: as before, a stack is dropped with its mesh.
   Whole_Map    : Boolean := True;
   Hold_Wait    : Boolean := False;          --  --hold-wait: a scripted run does not end before the map is held
   Show_Mem     : Boolean := False;          --  --mem: what the process holds, said at the end of a scripted run
   Hold_Cap     : constant := 256;           --  jobs without a mesh out at once
   Hold_Budget  : constant := 128;           --  and their results taken a frame at most,
   Hold_Frame_Ms : constant := 0.5;          --  or until keeping them has taken this long of the frame
   Hold_Out     : constant Flag_Grid_Access := new Flag_Grid'(others => [others => False]);
   Hold_Stale   : constant Flag_Grid_Access := new Flag_Grid'(others => [others => False]);   --  (kept before a load)
   type Gen_Grid is array (0 .. Chunks_XY - 1, 0 .. Chunks_XY - 1) of Natural;
   type Gen_Grid_Access is access Gen_Grid;
   Held_Gen     : constant Gen_Grid_Access := new Gen_Grid'(others => [others => 0]);   --  the edits each was kept at
   Holds_Out_N  : Natural := 0;
   Holds_Taken  : Natural := 0;              --  results without a mesh kept, all told
   Hold_Ms      : Float := 0.0;              --  the workers' time in them
   Hold_Main_Ms, Hold_Main_Max : Float := 0.0;   --  the main thread's in asking and keeping, all told and the worst frame
   type Coord_List is array (1 .. Chunks_XY * Chunks_XY) of Coord;
   type Coord_List_Access is access Coord_List;
   Hold_Order   : Coord_List_Access;         --  every stack, nearest the first view first
   Hold_At      : Natural := 0;              --  how far through it the looking is
   Hold_Since   : Natural := 0;              --  stacks looked at since one was last asked for
   Hold_Done    : Float := -1.0;             --  seconds from the first frame to the whole map held
   Hold_Began   : Time;
   Hold_Whole   : Boolean := False;          --  the looking has gone all round and found nothing to ask for, and none is out
   --  Scripted probes of what is held (the proofs in docs/systems/world.md, "The whole map held"):
   --  --save-at F PATH and --load-at F PATH save and load at frame F after the view filled (a save at 1 is
   --  taken before a --late dig); --probe-block X Y Z says at the end what block the simulation reads there.
   Save_At, Load_At : Natural := 0;
   Save_At_Path, Load_At_Path : Unbounded_String;
   type Probe is record
      X, Y, Z : Float := 0.0;
   end record;
   Probes  : array (1 .. 8) of Probe;
   Probe_N : Natural := 0;
   function Held (CX, CY : Integer) return Boolean is (Castle.World_Blocks.Ground_Version (CX, CY) > 0);

   --  The far view (John, 2026-11-15: "let's figure out how to get everything
   --  in view"; Castle.Render, "The far view").  Past the view, the land is
   --  drawn from tiles of coarser cells (Castle.Lod), in rings about the
   --  focus: level 1 from where the stacks' ring ends to twice as far, each
   --  level after to twice as far again, and the last level over the whole
   --  map, always, so that something is under everything from the first
   --  seconds.  The workers make them (after all the view asks, before what
   --  is only held); a tile whose stacks are edited is made again once it
   --  shows, not more often than its level's Far_Again_S.  --no-lod: none.
   Far_On    : Boolean := True;
   Far_Wait  : Boolean := False;           --  --far-wait: a scripted run does not end before the far view is whole
   Settle_Frames : Natural := 0;           --  --settle N: nor before N frames with nothing more coming in
   type Far_State is (None, Requested, Loaded);
   type Far_Tile is record
      State    : Far_State := None;
      Dirty    : Boolean := False;         --  tile or contour rim edited since it was asked for
      Again    : Boolean := False;         --  asked for again, its mesh drawn until the new one comes
      Built_At : Float := 0.0;             --  when its mesh came (seconds from the first frame)
   end record;
   type Far_Tile_Grid is array (Castle.Lod.Level, 0 .. Chunks_XY / 2 - 1, 0 .. Chunks_XY / 2 - 1) of Far_Tile;
   type Far_Tile_Grid_Access is access Far_Tile_Grid;
   Far_Tiles   : constant Far_Tile_Grid_Access := new Far_Tile_Grid;
   Far_Out     : Natural := 0;             --  tiles the workers have in hand
   Far_Whole   : Boolean := False;         --  nothing wanted is missing, none is in hand
   Far_Fresh   : Boolean := False;         --  and none that shows is waiting to be made again for an edit
   Far_Made    : Natural := 0;
   Far_Ms      : Float := 0.0;             --  the workers' time in them
   Far_Done    : Float := -1.0;            --  seconds from the first frame to the far view whole
   Far_Began   : Time;
   Far_Started : Boolean := False;
   Far_Scan    : Natural := 0;
   Far_Scanned : Natural := 0;             --  when every tile was last looked at, and where the focus was
   Far_At_X, Far_At_Y : Float := -1.0E6;
   Far_Budget  : constant := 64;           --  tiles taken a frame
   Far_Again_S : constant array (Castle.Lod.Level) of Float := [2.0, 4.0, 8.0, 16.0];

   --  A contour reads one cell beyond its tile. At level four the
   --  whole outer 16-block strip can change a neighbour's diagonal.
   procedure Far_Touch (Xa, Ya, Xb, Yb : Integer) is
   begin
      if Far_On then
         for L in Castle.Lod.Level loop
            declare
               Side : constant Positive := Chunk_B * Castle.Lod.Cell_B (L);
               Pad  : constant Positive := (if Castle.Mesher.Half_Blocks then Castle.Lod.Cell_B (L) else 1);
            begin
               for TX in Integer'Max (0, Xa - Pad) / Side .. Integer'Min (Size_B - 1, Xb + Pad) / Side loop
                  for TY in Integer'Max (0, Ya - Pad) / Side .. Integer'Min (Size_B - 1, Yb + Pad) / Side loop
                     Far_Tiles (L, TX, TY).Dirty := True;
                  end loop;
               end loop;
            end;
         end loop;
      end if;
   end Far_Touch;

   W     : World;
   Flow_Debug : Boolean := False;              --  --flowmap: water coloured by its current
   Water_Steps : Natural := 8;                 --  --watersteps N: water drawn in steps of 1/N block (0: one sheet)
   Win   : Window;
   Cam   : Castle.Camera.State;
   Meshed       : Natural := 0;
   Worker_Ms    : Float := 0.0;

   function Material_At (Bx, By, Bz : Integer) return Material is
     (Castle.World_Blocks.Block_At (Bx, By, Bz).Mat);

   --  The map routes are planned on (Castle.Nav), 30 m round the camera's
   --  focus: every 0.5 m cell a serf can stand in, at the level nearest the
   --  focus, coloured by how quick it is to cross (blue a footpath or planks,
   --  green grass, yellow sand or rock, orange bog or brush, red wading);
   --  where nothing is drawn no one walks: walls, trunks, deep water, cliffs
   --  too tall to stand under.
   procedure Show_Walking_Map is
      R  : constant := 60;                    --  cells
      Cx : constant Integer := Integer (Float'Floor (Cam.X / Castle.Nav.Cell_M));
      Cy : constant Integer := Integer (Float'Floor (Cam.Y / Castle.Nav.Cell_M));
   begin
      for X in Cx - R .. Cx + R loop
         for Y in Cy - R .. Cy + R loop
            if (X - Cx) ** 2 + (Y - Cy) ** 2 <= R * R then
               declare
                  N    : Natural;
                  F    : Castle.Nav.Floor_List;
                  Pick : Natural := 0;
               begin
                  Castle.Nav.Floors_At (X, Y, N, F);
                  for I in 1 .. N loop
                     if F (I).Speed > 0.0 and then
                       (Pick = 0 or else abs (Float (F (I).Z) * 0.25 - Cam.Z) < abs (Float (F (Pick).Z) * 0.25 - Cam.Z))
                     then
                        Pick := I;
                     end if;
                  end loop;
                  if Pick > 0 then
                     declare
                        S  : constant Float := F (Pick).Speed;
                        Z  : constant Float := Float (F (Pick).Z) * 0.25 + 0.06;
                        Yc : constant Float := (Float (Y) + 0.5) * Castle.Nav.Cell_M;
                        C  : constant Castle.Marks.Colour :=
                          (if S >= 1.1 then (0.3, 0.6, 1.0, 0.45)
                           elsif S >= 0.9 then (0.3, 0.9, 0.3, 0.35)
                           elsif S >= 0.7 then (1.0, 0.9, 0.2, 0.45)
                           elsif S >= 0.45 then (1.0, 0.55, 0.1, 0.5)
                           else (1.0, 0.15, 0.1, 0.55));
                     begin
                        Castle.Marks.Strip ((Float (X) * Castle.Nav.Cell_M + 0.2, Yc, Z),
                                            (Float (X + 1) * Castle.Nav.Cell_M - 0.2, Yc, Z), 0.42, C);
                     end;
                  end if;
               end;
            end if;
         end loop;
      end loop;
   end Show_Walking_Map;

   --  Where a well would find water, 30 m round the camera's focus, a square a
   --  metre: the heat map of the aquifer (Castle.Geology.Well_Info), which is
   --  a field, not blocks.  Hue the yield, red poor through yellow to blue
   --  good; darker the further down the water lies (15 m and more darkest).
   procedure Show_Well_Map is
      R  : constant := 30;
      Cx : constant Integer := Integer (Float'Floor (Cam.X));
      Cy : constant Integer := Integer (Float'Floor (Cam.Y));
      function Mix (A, B : Float; T : Float) return Float is (A + (B - A) * T);
   begin
      for X in Cx - R .. Cx + R loop
         for Y in Cy - R .. Cy + R loop
            if (X - Cx) ** 2 + (Y - Cy) ** 2 <= R * R then
               declare
                  Xm : constant Float := Float (X) + 0.5;
                  Ym : constant Float := Float (Y) + 0.5;
                  Z  : constant Float := Castle.Nav.Surface_Z (Xm, Ym);
                  Depth, Yield : Float;
               begin
                  if Z >= 0.0 then
                     Castle.Geology.Well_Info (W, Xm, Ym, Depth, Yield);
                     declare
                        T    : constant Float := Float'Max (0.0, Float'Min (1.0, Yield));
                        Dark : constant Float := 1.0 - 0.6 * Float'Min (1.0, Float'Max (0.0, Depth / 15.0));
                        C    : constant Castle.Marks.Colour :=
                          (if T < 0.5
                           then (Dark * Mix (0.59, 0.88, 2.0 * T), Dark * Mix (0.27, 0.8, 2.0 * T),
                                 Dark * Mix (0.18, 0.35, 2.0 * T), 0.7)
                           else (Dark * Mix (0.88, 0.16, 2.0 * T - 1.0), Dark * Mix (0.8, 0.55, 2.0 * T - 1.0),
                                 Dark * Mix (0.35, 0.92, 2.0 * T - 1.0), 0.7));
                     begin
                        Castle.Marks.Strip ((Float (X) + 0.08, Ym, Z + 0.07), (Float (X + 1) - 0.08, Ym, Z + 0.07),
                                            0.84, C);
                     end;
                  end if;
               end;
            end if;
         end loop;
      end loop;
   end Show_Well_Map;

   ------------------------------------------------------------------ the colony

   function Motion_Of (A : Castle.Colony.Act) return Castle.Serfs.Motion_Kind is
     (case A is
         when Castle.Colony.Standing     => Castle.Serfs.Stand,
         when Castle.Colony.Walking      => Castle.Serfs.Walk,
         when Castle.Colony.Picking      => Castle.Serfs.Pick,
         when Castle.Colony.Putting_Down => Castle.Serfs.Put_Down,
         when Castle.Colony.Chopping     => Castle.Serfs.Chop,
         when Castle.Colony.Sneaking     => Castle.Serfs.Sneak,
         when Castle.Colony.Aiming       => Castle.Serfs.Aim,
         when Castle.Colony.Eating       => Castle.Serfs.Eat,
         when Castle.Colony.Sleeping     => Castle.Serfs.Sleep,
         when Castle.Colony.Stirring     => Castle.Serfs.Stir,
         when Castle.Colony.Eating_Seated => Castle.Serfs.Sit_Eat,
         when Castle.Colony.Dead         => Castle.Serfs.Lie);

   --  The colony's trees are the generator's (Castle.Flora).
   pragma Compile_Time_Error (Castle.Colony.Tree_Cell_B /= Castle.Flora.Tree_Cell,
                              "the colony's tree cells must be the generator's");

   function Colony_Tree (I, J : Integer) return Castle.Colony.Tree_Info is
      T : constant Castle.Flora.Tree := Castle.Flora.Tree_At (W, I, J);
   begin
      if not T.Valid then
         return (others => <>);
      end if;
      return (Valid => True,
              Kind => (case T.Kind is
                          when Castle.Flora.Broadleaf | Castle.Flora.Aspen => Castle.Colony.Broadleaf,
                          when Castle.Flora.Spruce | Castle.Flora.Pine     => Castle.Colony.Conifer,
                          when Castle.Flora.Apple                          => Castle.Colony.Apple),
              Bx => T.Bx, By => T.By, Bz => T.Bz, Trunk_W => T.Trunk_W, Trunk_H => T.Trunk_H);
   end Colony_Tree;

   procedure Refresh_Crowns (Xa, Ya, Xb, Yb : Integer);

   procedure Colony_Tree_Shape
     (I, J  : Integer;
      Visit : not null access procedure (Bx, By, Bz : Integer; M : Material))
   is
      T : constant Castle.Flora.Tree := Castle.Flora.Tree_At (W, I, J);
   begin
      Castle.Flora.Tree_Blocks (T, Visit);
      if Castle.Mesher.Full_Trees and then T.Valid and then T.Leaf /= Apple_Leaves then
         Refresh_Crowns (T.Bx, T.By, T.Bx, T.By);
      end if;
   end Colony_Tree_Shape;

   --  A serf for every member, dressed for their job and the season, told
   --  each frame where the member is and what they are doing.
   --  Buildings drawn turned (Castle.Render.Set_Turns; --turn-houses): each house's turn, for what is
   --  drawn from its place.  What is the house's own (its door's leaf, its trim, its bed) and whoever
   --  is within its walls is drawn through it; filled by Show_Turns, a frame behind at the most.
   type House_Turn is record
      Radians : Float := 0.0;                      --  (0: it is drawn as it stands)
      Pivot   : Vec3 := (0.0, 0.0, 0.0);
      People  : Boolean := False;                  --  whoever is within its walls as they stand is drawn through it
                                                   --  (not a storehouse's that is walked where it is drawn)
   end record;
   --  (one past every house's: the stable's building beside a path at 45 degrees, as its roof is to the cutaway)
   Stable_K : constant := Castle.Colony.Max_Houses + 1;
   House_Turns : array (1 .. Stable_K) of House_Turn;
   --  (Part: how much of its turn, 1 all of it: Turned_Part)
   procedure Through_Turn (K : Natural; P : in out Vec3; Yaw : in out Float; Part : Float := 1.0) is
   begin
      if K in House_Turns'Range and then House_Turns (K).Radians /= 0.0 then
         declare
            T : House_Turn renames House_Turns (K);
            C : constant Float := Cos (T.Radians * Part);
            S : constant Float := Sin (T.Radians * Part);
            D : constant Vec3 := P - T.Pivot;
         begin
            P := (T.Pivot.X + C * D.X - S * D.Y, T.Pivot.Y + S * D.X + C * D.Y, P.Z);
            Yaw := Yaw + T.Radians * Part;
         end;
      end if;
   end Through_Turn;

   --  Fit the stand and the moving ladder in the house frame. Both
   --  the worker and the prop then take their usual single turn.
   function Eave_Seat (H : Positive; L : Castle.Colony.Ladder_View) return Castle.Props.Ladder_Seat is
      F : constant Castle.Buildings.House := Castle.Colony.House_Design (H);
      U : constant Vec3 := (Float (F.Ux), Float (F.Uy), 0.0);
      V : constant Vec3 := (Float (F.Vx), Float (F.Vy), 0.0);
      Outward : constant Vec3 := (case L.Side is
         when 1 => V * (-1.0), when 2 => V, when 3 => U * (-1.0), when others => U);
   begin
      return Castle.Props.Seat_Ladder (L.Foot, L.Top, Outward, Float (F.Pad + Castle.Buildings.Eave_B (F)) * 0.25);
   end Eave_Seat;
   --  A prop of house K's own, on the ground at P, through its turn.
   procedure Put_In_House (K : Natural; L : Castle.Figures.Look_Id; P : Vec3; Yaw : Float) is
      Q : Vec3 := P;
      A : Float := Yaw;
   begin
      Through_Turn (K, Q, A);
      Castle.Props.Put (L, Q, A);
   end Put_In_House;

   --  The house each member is drawn through the turn of (0: none), for the pointer (Drawn_Person).
   Turned_In : array (1 .. Castle.Colony.Max_Members) of Natural := [others => 0];
   --  How much of that turn each is drawn through.  All of it within its walls, and about them as
   --  far as its builder works; **a storehouse's builder, further off, less and less** (Ease_M: none
   --  of it that much further), so that coming to its work and going from it it is nowhere drawn
   --  to jump: the storehouse is turned about its middle, and at the edge of where its builder works
   --  the whole turn is some six metres.  A storehouse has its own yard round it, wider than that;
   --  a hovel's builder is drawn as before, all or nothing (its neighbours stand nearer than that).
   Turned_Part : array (1 .. Castle.Colony.Max_Members) of Float := [others => 1.0];
   Ease_M : constant := 6.0;
   --  A builder of the stable's building beside a path at 45 degrees kept drawn through its turn between
   --  its bouts (John, 2026-12-05: "serfs snap back and fourth when building the stables"): Stable_Held,
   --  whoever was drawn through it and has not gone its reach from its blocks; Stable_Box, the box its
   --  blocks stand in (x0, y0, x1, y1: Show_Turns).  --no-stable-kept: only while the colony has it at, or
   --  on its way to, a block, by how far it is from that block, as before.
   Stable_Kept : Boolean := True;
   Stable_Held : array (1 .. Castle.Colony.Max_Members) of Boolean := [others => False];
   Stable_Box  : array (1 .. 4) of Float := [others => 0.0];
   Stable_Rho  : Float := 3.0;      --  (three metres, and the furthest a corner of that box is from the point it turns about)
   --  How much of a building's turn one at P, D metres further off than where all of it is on, is drawn
   --  through (Castle.Serfs.Turn_Paced; John, 2026-12-05: "they walk through the square and then speed up
   --  real fast moving to the corner of the square").  A turn of an eighth about a storehouse's middle is
   --  some eight metres sideways at the edge of where its builder works, and more further out: put on over
   --  the six metres before that (Ease_M, as it was) it drew a carrier at three times its pace.  Here it is
   --  put on by the logarithm of how far off it is (D beyond where the turn is whole, Rho the furthest that
   --  ring lies from the point turned about: no point D out is further from that point than Rho + D), so
   --  that however it walks it is carried sideways at no more than Turn_Crab of its pace (its pace itself:
   --  1.4 times as fast all told walking straight in), from 1.2 times Rho further out.  It cannot be had
   --  for nothing while the building's blocks stand in one place and are drawn in another: the sideways
   --  way is there to go.
   function Part_Out (Radians, D, Rho : Float) return Float is
   begin
      if D <= 0.0 or else Radians = 0.0 then
         return 1.0;
      end if;
      return Float'Max (0.0, 1.0 - Castle.Serfs.Turn_Crab * Log ((Rho + D) / Rho) / abs Radians);
   end Part_Out;

   function Is_Stool (Delivery : Castle.Colony.Table_View) return Boolean is
     (Castle.Equipment."=" (Delivery.Kind, Castle.Equipment.Make_Stool));
   function Is_Shelf (Delivery : Castle.Colony.Table_View) return Boolean is
     (Castle.Equipment."=" (Delivery.Kind, Castle.Equipment.Make_Shelves));
   function Is_Smoker (Delivery : Castle.Colony.Table_View) return Boolean is
     (Castle.Equipment."=" (Delivery.Kind, Castle.Equipment.Make_Smoking_Rack));
   function Grip_Width (Stool : Boolean) return Float is
     (if Stool then Castle.Props.Stool_Half_M else Castle.Props.Table_Half_M);
   --  The stool comes ready jointed. Turn it feet down on the way to
   --  the floor, then slide it under the near edge of the table.
   function Lowering (Delivery : Castle.Colony.Table_View) return Float is
     (if Is_Stool (Delivery) then 0.65 elsif Is_Shelf (Delivery) then Castle.Equipment.Shelf_Turn else 0.25);
   function Stool_Depth (Done : Float) return Float is
     (0.05 + 0.47 * (1.0 - Done * Done * (3.0 - 2.0 * Done)));

   --  First lower the bundle, then set up the trestles and boards.
   function Table_Assembly (Delivery : Castle.Colony.Table_View) return Float is
     (Float'Max (0.0, (Delivery.Progress - Lowering (Delivery)) / (1.0 - Lowering (Delivery))));

   function Pack_For (K : Castle.Colony.Item_Kind) return Castle.Props.Sack_Load is
     (case K is
         when Castle.Colony.Vegetable_Seed => Castle.Props.Garden_Load,
         when Castle.Colony.Seed_Grain     => Castle.Props.Sowing_Load,
         when Castle.Colony.Ration_Bread   => Castle.Props.Bread_Load,
         when others                       => Castle.Props.Bagged);

   --  The opening stores and ordinary freight occupy the same cart bed.
   function On_Board (C : Castle.Colony.Cart_View; R : Castle.Colony.Cart_Report)
     return Castle.Colony.Per_Kind is
   begin
      return Goods : Castle.Colony.Per_Kind := R.Goods do
         for K in Castle.Colony.Cart_Provision loop
            Goods (K) := Goods (K) + C.Stores (K);
         end loop;
      end return;
   end On_Board;

   --  The kit or the salt is packed at the front of the bed.
   function Front_Taken (C : Castle.Colony.Cart_View) return Boolean is
     ((C.Kit and then not Castle.Colony.Full_Caravan and then Castle.Props.Kit_With_Loads) or else C.Salt > 0);

   function Cargo (Goods : Castle.Colony.Per_Kind) return Castle.Props.Cart_Freight is
      package CP renames Castle.Props;
      use Castle.Colony;
      F : CP.Cart_Freight := CP.Empty_Bed;
   begin
      for K in Item_Kind loop
         if Goods (K) > 0 then
            declare
               Trip : constant Positive := Natural'Max (1, Carry_Limit (K));
               Loads : constant Positive := (Goods (K) + Trip - 1) / Trip;
            begin
               case K is
                  when Wood       => F (CP.Timber) := Goods (K);
                  when Stone      => F (CP.Fieldstones) := Goods (K);
                  when Hide       => F (CP.Folded_Hides) := Goods (K);
                  when Straw      => F (CP.Bundled_Straw) := Loads;
                  when Berries    => F (CP.Berry_Load) := Loads;
                  when Vegetables => F (CP.Root_Load) := Loads;
                  when Apples     => F (CP.Apple_Load) := Loads;
                  when Grain      => F (CP.Grain_Load) := Loads;
                  when Cart_Provision => F (Pack_For (K)) := Loads;
                  when Fish       => null;      --  (each drawn as it is, beside the rest: Show_Cart)
                  when others     => F (CP.Bagged) := F (CP.Bagged) + Loads;
               end case;
            end;
         end if;
      end loop;
      return F;
   end Cargo;

   --  A sealed jar or bundle fits in the supporting palm. The cook's
   --  transfer to the pot already has its own two-handed animation.
   function In_Palm (I : Positive) return Boolean is
      use Castle.Colony;
      package EQ renames Castle.Equipment;
   begin
      return Carrying (I) in Hive_Goods and then Kitchen_And_Kit (I).Kind not in EQ.Carry_Food | EQ.Tip_Food;
   end In_Palm;

   function Hand_Share (Count : Natural) return Float is
     (Float'Min (1.0, Float (Count) / Float (Castle.Colony.Carry_Limit (Castle.Colony.Straw))));

   --  Start from the real bed count, before the ownership change.
   --  The end tie can be shared with the load just crossing the rail.
   function Cart_Ties (Units : Natural; R : Castle.Colony.Rail_View) return Castle.Piles.Shares is
      use Castle.Colony;
      Capacity : constant Positive := Carry_Limit (Straw);
      Phase : constant Float := (if R.Stowing then R.Progress else 1.0 - R.Progress);
   begin
      if R.Kind = Straw and then R.Count > 0 then
         return Castle.Piles.Divide (Units + (if R.Stowing then R.Count else 0), R.Count, Capacity,
                                     Float'Max (0.0, Float'Min (1.0, (Phase - 0.80) / 0.19)));
      end if;
      return (Units / Capacity, Hand_Share (Units mod Capacity), 0.0, False);
   end Cart_Ties;

   function End_Tie (T : Castle.Piles.Shares) return Float is
     (if T.Part > 0.0 then T.Part else 1.0);

   function Open_Ties (B : Castle.Piles.Bed; T : Castle.Colony.Pile_Transfer) return Castle.Piles.Ties is
     (Castle.Piles.Untie (B, T.Total, T.Amount, Castle.Colony.Carry_Limit (Castle.Colony.Straw),
                          (if T.Stowing then T.Progress else 1.0 - T.Progress)));

   procedure Still_Tied (B : Castle.Piles.Bed; T : Castle.Piles.Ties) is
      package P renames Castle.Piles;
   begin
      P.Put (B, P.Sheaves, T.Full);
      if T.Part > 0.0 then
         Castle.Props.Put_In (Castle.Props.Sheaf, P.Place (B, P.Sheaves, T.Full + 1, T.Part));
      end if;
   end Still_Tied;

   procedure At_Stack (I : Positive) is
      use Castle.Colony;
      T : Pile_Transfer renames Pile_Load (I);
   begin
      T := (if Pile_Poses then At_Loading_Pile (I) else (others => <>));
      if T.Place = 0 and then T.Site = 0 then
         return;
      end if;
      --  Two carts can call at one bay. Show the exposed load once.
      if (for some J in 1 .. I - 1 => Serf_Of (J) > 0 and then Pile_Load (J).Place = T.Place
           and then Pile_Load (J).Site = T.Site and then Pile_Load (J).Kind = T.Kind)
      then
         T := (others => <>);
         return;
      end if;
      declare
         B : constant Stack_Bed :=
           (if T.Site = 0 then Stack_At (T.Place)
            else Site_Stack_At (T.Site, (if T.Kind = Wood then Castle.Piles.Logs else Castle.Piles.Sheaves)).Bed);
      begin
         Castle.Serfs.Work_At_Pile
           (Serf_Of (I), (if T.Kind = Straw then Open_Ties (B, T).Moving
                         else Castle.Piles.Place (B, Castle.Piles.Logs, T.Slot)), T.Progress, T.Stowing,
            Share => (if T.Kind = Straw then Hand_Share (T.Amount) else 1.0));
      end;
   end At_Stack;

   procedure At_Workshop_Rack (I : Positive) is
      use Castle.Colony;
      package WR renames Castle.Workrooms;
      T : Rack_Transfer renames Rack_Log (I);
   begin
      T := (if Rack_Poses then At_Log_Rack (I) else (others => <>));
      if T.House = 0 then
         return;
      elsif T.Outside then
         declare
            P : constant WR.Store_Plan := Store_Plan (T.House);
         begin
            Castle.Serfs.Work_At_Rack (Serf_Of (I), P.Outward * (-1.0), WR.Log_Base (P, T.Slot),
                                       T.Outside, T.Slot, T.Progress, T.Stowing);
         end;
      else
         declare
            P : constant WR.Plan := Room_Plan (T.House);
         begin
            Castle.Serfs.Work_At_Rack (Serf_Of (I), P.Y, WR.Log_Base (P, T.Slot),
                                       T.Outside, T.Slot, T.Progress, T.Stowing);
         end;
      end if;
   end At_Workshop_Rack;

   procedure At_Cart_Side (I : Positive) is
      package CP renames Castle.Props;
      use Castle.Colony;
      R : Rail_View renames Rail (I);
   begin
      R := (others => <>);
      if not Cart_Cargo or else not Rail_Poses then
         return;
      end if;
      R := At_Rail (I);
      if R.Kind not in Wood | Straw | Stone | Fish | Cart_Provision then
         R := (others => <>);
         return;
      end if;
      declare
         C : constant Cart_View := Cart_Of (R.Cart);
         Trip : constant Cart_Report := Report_On_Cart (R.Cart);
         Goods : Per_Kind := On_Board (C, Trip);
         T : constant Castle.Piles.Shares := Cart_Ties (Goods (Straw), R);
         Along : constant Vec3 := (Cos (C.Turn), Sin (C.Turn), 0.0);
         Sideways : constant Vec3 := (-Along.Y, Along.X, 0.0);
         Across : constant Vec3 := (if Dot (Where (I) - C.At_P, Sideways) > 0.0 then Sideways * (-1.0) else Sideways);
         Front : constant Boolean := Front_Taken (C);
         Pad : constant Boolean := Crock_Poses and then Trip.Stew > 0;
         Slot : CP.Bed_Place;
      begin
         if R.Stowing then
            Goods (R.Kind) := Goods (R.Kind) + R.Count;
         end if;
         if R.Kind = Stone then
            Castle.Serfs.Work_With_Tray (Serf_Of (I), Across, C.At_P.Z + CP.Cart_Side_M, R.Progress, R.Stowing,
              CP.Stones_On_Bed (C.At_P, C.Turn, Cargo (Goods), R.Count, Front, Pad, Across, End_Tie (T)));
            return;
         elsif R.Kind = Fish then
            --  The last of the load, whichever way they are going. Show_Cart
            --  leaves them off the bed until they are down on it.
            Castle.Serfs.Work_With_Fish (Serf_Of (I), Across, C.At_P, R.Progress, R.Stowing,
              [for K in 1 .. Natural'Min (2, R.Count) =>
                 Castle.Fish_Stock.On_Cart (C.At_P, C.Turn, Goods (Fish) - R.Count + K, Front, Pad)]);
            return;
         end if;
         Slot := CP.On_Bed (C.At_P, C.Turn, Cargo (Goods),
                            (if R.Kind = Wood then CP.Timber elsif R.Kind = Straw then CP.Bundled_Straw
                             else Pack_For (R.Kind)),
                            Front, Pad, Across, (if R.Kind = Straw then T.Moving else End_Tie (T)));
         if R.Kind = Straw and then T.Shared then
            Slot.Rest.O.Z := Slot.Rest.O.Z + 2.0 * CP.Sheaf_Half_M * Sqrt (T.Part);
            Slot.Clear_Z := Float'Max (Slot.Clear_Z, Slot.Rest.O.Z);
         end if;
         Castle.Serfs.Work_At_Rail (Serf_Of (I), Across, Slot.Rest, C.At_P.Z + CP.Cart_Side_M, Slot.Clear_Z,
                                    (if R.Kind = Wood then CP.Log_Half_M elsif R.Kind = Straw then CP.Sheaf_Half_M
                                     else CP.Sack_Half_M),
                                    R.Progress, R.Stowing);
      end;
   end At_Cart_Side;

   --  Use the same sleeping place for the worker, the tied load
   --  and the mat. A second query could pick another family member.
   type Pallet_Stroke is record
      Work : Castle.Colony.Pallet_View;
      Bed : Castle.Poses.Frame;
      Contact : Vec3;
      Turn : Natural := 0;      --  zero for ground already walked as drawn
   end record;
   Making : array (1 .. Castle.Colony.Max_Members) of Pallet_Stroke;

   --  Draw the heap and aim the last throw at the same crown.
   function Heap_Size (Loads : Natural) return Vec3 is
     (case Loads is
         when 0 => (0.0, 0.0, 0.0),
         when 1 => (0.3825, 0.27, 0.285), when 2 .. 3 => (0.4875, 0.345, 0.3975),
         when 4 .. 7 => (0.60, 0.42, 0.555), when others => (0.75, 0.50, 0.75));

   function Rack_Fold (V : Castle.Colony.Rack_View) return Float is
     (if Castle.Rack_Delivery."=" (V.Shipment.Phase, Castle.Rack_Delivery.Folding)
      then V.Progress else 1.0 - V.Progress);

   --  One hinge for the drawing and the worker's two hands.
   function Rack_Frame (V : Castle.Colony.Rack_View) return Castle.Poses.Frame is
      use Castle.Rack_Delivery;
      R : Shipment renames V.Shipment;
      Rest : constant Site := (if R.Phase = Folding then R.Origin else R.Target);
      Up : constant Vec3 := (0.0, 0.0, 1.0);
      Y : constant Vec3 := Cross (Up, Rest.X);
      Behind : constant Boolean := R.Hand > 0 and then Dot (Castle.Colony.Where (R.Hand) - Rest.Base, Y) > 0.0;
   begin
      return Hinge (Rest, Rack_Fold (V), Behind, Castle.Colony.At_Store_Rack (Rest.Base));
   end Rack_Frame;

   procedure Show_Members is
      use Castle.Colony;
      use type Castle.Bodies.Outfit;
      use type Castle.Equipment.Kit;
      Load : constant Table_View := Table_Delivery;
      Rack : constant Rack_View := Rack_Work;
      function Shoulder_Table (I : Positive) return Boolean is
        (Load.Hand = I and then (Load.Phase in Lifting_Table | Carrying_Table | Stowing
                                or else (Load.Phase = Setting_Table and then Load.Progress < Lowering (Load))));
      function Rack_Contact (P : Castle.Fisher_Huts.Plan; Done : Float) return Vec3 is
         G : constant Vec3 := Castle.Hut_Fittings.Parcel_Grip (Done);
      begin
         return P.Smoking_Rack + P.U * G.X + P.V * G.Y + (0.0, 0.0, G.Z);
      end Rack_Contact;
      function Target (I : Positive; Trip : Cleanout_View) return Vec3 is
      begin
         if Trip.Loaded and then Trip.Phase >= 0.0 then
            declare
               C : constant Compost_View := Compost_At (Trip.Yard);
            begin
               return C.Centre + (0.0, 0.0, Heap_Size (C.Fresh + C.Ripe).Z);
            end;
         end if;
         if Load.Hand = I and then Load.Phase = Setting_Table and then Is_Smoker (Load) then
            return Rack_Contact (Fisheries.Layout (Load.Home), Table_Assembly (Load)) - (0.0, 0.0, 0.12);
         end if;
         if Load.Hand = I and then Load.Phase = Setting_Table and then not Is_Shelf (Load) then
            declare
               Edge : constant Vec3 :=
                 (if Is_Stool (Load) then (0.0, Stool_Depth (Table_Assembly (Load)) + 0.13, 0.35)
                  else Castle.Props.Table_Grip (Table_Assembly (Load)));
            begin
               --  Put_Down aims the wrists 12 cm above the target.
               return Load.Place + Bench_Across (Load.Home) * Edge.Y + (0.0, 0.0, Edge.Z - 0.12);
            end;
         end if;
         if Home_Meal (I) = At_Table and then Home_Of (I) > 0 then
            return Work_Spot (I) + Bench_Across (Home_Of (I)) * 0.17;
         end if;
         return Work_Spot (I);
      end Target;
      function Hands (I : Positive) return Castle.Equipment.Hand_Work is
         package EQ renames Castle.Equipment;
         use type EQ.Action;
         Job : EQ.Hand_Work := Kitchen_And_Kit (I);
      begin
         if Rack.Shipment.Hand = I and then Rack.Shipment.Next in Castle.Rack_Delivery.Pails
           and then Rack.Action in Lifting_Load .. Lowering
         then
            --  The pail hangs by its bail just as it does on the way
            --  to the well. This is freight, never a second tool loan.
            return (Kind => (if Rack.Action = Lifting_Load then EQ.Take_Tool
                             elsif Rack.Action = Bearing then EQ.Carry_Tool else EQ.Return_Tool),
                    Which => EQ.Bucket, Progress => Rack.Progress,
                    Target => (if Rack.Action = Lowering then
                                  Castle.Rack_Delivery.Pail_At
                                    (Rack.Shipment.Target, Castle.Caravan.Rack_Load'Val (Natural'Min (3, Rack_Stock (EQ.Bucket))))
                               else Rack.Place) + (0.0, 0.0, Castle.Caravan.Rack_Grip (Rack.Shipment.Next)),
                    others => <>);
         elsif Job.Kind in EQ.Crock_Work and then not Crock_Poses then
            return EQ.At_Rest;
         elsif Job.Kind = EQ.Dip_Bucket then
            --  Walkable cells span four columns. Follow this one to
            --  its bed so a sloping bank uses the right water depth.
            declare
               X : constant Integer := Integer (Float'Floor (Job.Target.X * 4.0));
               Y : constant Integer := Integer (Float'Floor (Job.Target.Y * 4.0));
               Floor : Integer := Integer (Job.Target.Z * 4.0) - 1;
               Depth : Integer;
               Rows : Positive := 1;
            begin
               while Floor > 0 and then Material_At (X, Y, Floor - 1) = Castle.Blocks.Water loop
                  Floor := Floor - 1;
               end loop;
               Depth := Castle.Water.Depth_At (X, Y, Floor);
               if Depth >= 0 then
                  Job.Target.Z := (Float (Floor) + Float (Depth) / Float (Castle.Water.Unit)) * 0.25;
               else
                  while Floor + Rows < Height_B and then Material_At (X, Y, Floor + Rows) = Castle.Blocks.Water loop
                     Rows := Rows + 1;
                  end loop;
                  Job.Target.Z := Castle.Geology.Water_Level (W, X, Y, Floor, Rows) * 0.25;
               end if;
            end;
         end if;
         return Job;
      end Hands;
      Winter : constant Boolean := Force_Winter
        or else Castle.Climate."=" (Castle.Climate.Season_Of (Castle.Climate.Day_Of_Year (Game_Clock)),
                                    Castle.Climate.Winter);
      --  (a look of voxel parts takes some milliseconds to make: at most one is made again a frame,
      --  the rest next frame, so that the whole band dressed for winter at once is no hitch)
      Restyled : Natural := 0;
   begin
      if not Placed then
         return;                       --  (walking in: nowhere until the colony has put it on its way)
      end if;
      for I in 1 .. Members loop
         declare
            Bedding : constant Float := Castle.Colony.Bedding_Phase (I);
            Dressing : constant Dressing_View := Dressing_At (I);
            Sweep : constant Float := Mucking_Phase (I);
            Trip : constant Cleanout_View := Cleanout_At (I);
            Mat : Pallet_Stroke renames Making (I);
            Job : Castle.Colony.Pallet_View renames Mat.Work;
            Stroke : constant Castle.Construction.Stroke := Castle.Colony.Building_Work (I);
            On_Step : constant Boolean := Castle.Colony.On_Work_Step (I);
            Moving_Bay : constant Boolean := Carrying_Scaffold (I);
            With_Bay : constant Boolean := Moving_Bay or else Scaffold_Of (I).Rungs > 0;
            --  A reassignment takes effect immediately, but the new
            --  outfit (especially a basket) must wait until the bay is back.
            --  Reconstruct this on a paused load as well as in motion.
            Building_Trade : Castle.Job_Ladder.Trade_Line renames Castle.Job_Ladder.Trades (Builder);
            --  The two offices stay recognisable whatever work is in hand.
            J : constant Castle.Bodies.Job_Kind :=
              (case Role_Of (I) is
                  when Lord   => Castle.Bodies.Lord,
                  when Priest => Castle.Bodies.Cleric,
                  when others => Castle.Scenario.Body_Job
                    (if With_Bay and then not Building_Trade.Rises_From (Job_Of (I))
                     then Building_Trade.Base else Job_Of (I)));
            Drawn : constant Natural := Hand_Cart (I);
            Pole : constant Natural := Fishing.Borrowed (I);
            Talk : constant Conversation_View := Conversation (I);
            Bale : constant Camp_Pack_View := Hand_Pack (I);
            On_Bench : constant Boolean := Fitting_Hive (I);
            Boards : constant Boolean := Rack.Shipment.Hand = I and then Rack.Action in Lifting_Load .. Lowering
              and then Rack.Shipment.Next not in Castle.Rack_Delivery.Pails;
            Braced : constant Boolean := Boards or else Bale.Phase in Carry_Pack | Lift_Pack
              or else (Bale.Phase = Set_Pack and then Bale.Progress < Castle.Caravan.Lowering (Bale.Kind));
            --  (asleep in winter its cloak is off its back: it lies under it)
            Off : constant Boolean := (Winter and then Doing (I) = Sleeping) or else Cloth_On;   --  (cloth: drawn apart)
            O : constant Castle.Bodies.Outfit := (Job => J, Winter => Winter, Cloak_Off => Off);
         begin
            Job := Pallet_Work (I);
            if Job.Resident > 0 then
               Mat.Bed := Castle.Pallets.Rest (Job.Place.Feet, Job.Place.Toward, Job.Place.Tuck_M);
               Mat.Contact := Castle.Pallets.Reach (Shown_At (I), Mat.Bed);
               Mat.Turn := (if Job.House > 0 and then not House_At (Job.House).Walk then Job.House else 0);
            end if;
            if Serf_Of (I) = 0 then
               Serf_Of (I) := Castle.Serfs.Spawn_Driven (Genome_Of (I), O, Where (I), 0.0);
               Outfit_Shown (I) := O;
            elsif (Outfit_Shown (I) /= O or else Castle.Serfs.Age_Of (Serf_Of (I)) /= Genome_Of (I).Age)
              and then (Restyled = 0 or else not Castle.Bodies.Voxels.Voxel_People)
            then
               Restyled := Restyled + 1;
               if Castle.Serfs.Age_Of (Serf_Of (I)) /= Genome_Of (I).Age then
                  Castle.Cloth.Free (Cloak_Cloth (I));
               end if;
               Castle.Serfs.Restyle (Serf_Of (I), O, Genome_Of (I));
               Outfit_Shown (I) := O;
            end if;
            if Serf_Of (I) > 0 then
               --  (up its ladder, where its feet are on the rungs)
               Castle.Serfs.Drive (Serf_Of (I), Shown_At (I),
                                   (if Pole /= 0 and then Doing (I) /= Walking then Castle.Serfs.Stand
                                    elsif Castle.Serfs.Shovels
                                      and then (if Earth_Shovels then Castle.Colony.Shovelling (I) else Castle.Colony.Digging (I))
                                    then Castle.Serfs.Dig
                                    elsif Job.Resident > 0 or else Handling_At (I) > 0 or else Rising_From_Table (I) or else
                                      (Braced and then (if Boards then Rack.Action /= Bearing else Bale.Phase /= Carry_Pack))
                                    then Castle.Serfs.Stand
                                    else Motion_Of (Doing (I))),
                                   (if Job.Resident > 0 then Mat.Contact else Target (I, Trip)),
                                   Log => Braced or else Shoulder_Table (I) or else (not On_Bench and then Carrying (I) in Wood | Straw | Hay | Carcass | Salt | Ladder | Cart_Provision)
                                          or else Castle.Goods.Stood_In (Carrying (I))
                                          or else (Drawn > 0 and then not Shaft_Grips),
                                   Buckets => Carrying (I) = Water,
                                   Across => Carrying (I) = Carcass,
                                   Shoulder => Braced or else Shoulder_Table (I) or else (not On_Bench and then Carrying (I) in Wood | Straw | Hay | Salt | Ladder | Cart_Provision)
                                               or else Castle.Goods.Stood_In (Carrying (I)),
                                   Grip_Half => (if Boards then Castle.Caravan.Rack_Half_Width (Rack.Shipment.Next)
                                                 elsif Braced then Castle.Caravan.Grip (Bale.Kind)
                                                 elsif Shoulder_Table (I) and then Is_Smoker (Load)
                                                   then Castle.Hut_Fittings.Parcel_Half_M
                                                 elsif Shoulder_Table (I) then Grip_Width (Is_Stool (Load))
                                                 elsif Carrying (I) = Wood then Grip_Half (Log)
                                                 elsif Carrying (I) = Straw then Grip_Half (Sheaf)
                                                 elsif Carrying (I) in Salt | Cart_Provision then Grip_Half (Sack)
                                                 else 0.0),
                                   Bowl => In_Palm (I) or else
                                     Castle.Colony."/=" (Castle.Colony.Bowl_Of (I), Castle.Colony.No_Bowl),
                                   Dining => Home_Meal (I) = At_Table,
                                   Building => Stroke, Work_Step => On_Step,
                                   Fork_Clear => On_Step and then Castle.Colony.Fork_Clear (I, Stroke),
                                   Cutting => Castle.Colony.Felling_Work (I),
                                   Dig_Phase => Castle.Colony.Dig_Phase (I),
                                   Drink_Phase => Castle.Colony.Drink_Phase (I),
                                   Tools => (True, Owned_Kit (I) and not Shelved_Kit (I), Hands (I)),
                                   Lead => Lead_Of (I) > 0,
                                   Muck_Stall => Sweep);
               if Load.Hand = I and then Load.Phase = Setting_Table and then Is_Smoker (Load)
                 and then Load.Progress >= Lowering (Load)
               then
                  declare
                     P : constant Castle.Fisher_Huts.Plan := Fisheries.Layout (Load.Home);
                     Done : constant Float := Table_Assembly (Load);
                  begin
                     Castle.Serfs.Fit_Parcel (Serf_Of (I), Rack_Contact (P, Done), P.U, Done);
                  end;
               elsif Sweep >= 0.0 then
                  Castle.Serfs.Dress_Field (Serf_Of (I), Sweep, Loaded => False, Heap => True);
               elsif Trip.Loaded or else Trip.Phase >= 0.0 then
                  Castle.Serfs.Dress_Field (Serf_Of (I), Trip.Phase, Trip.Loaded, Heap => True);
               elsif Dressing.Loaded or else Dressing.Phase >= 0.0 then
                  Castle.Serfs.Dress_Field (Serf_Of (I), Dressing.Phase, Dressing.Loaded);
               elsif Bedding >= 0.0 then
                  Castle.Serfs.Bed_Stall (Serf_Of (I), Bedding, Hand_Share (Carried (I)));
               elsif Job.Resident > 0 then
                  Castle.Serfs.Lay_Pallet (Serf_Of (I), Job.Progress, Hand_Share (Job.Sheaves), Mat.Contact, Mat.Bed.Y);
               end if;
               Castle.Serfs.Work_Hive (Serf_Of (I), Hive_Action (I), Hive_Phase (I), Work_Spot (I));
               if Pole /= 0 then
                  declare
                     package A renames Castle.Angling;
                     package S renames Castle.Serfs;
                     V : constant Fishing.Rod_View := Fishing.Rod (Pole);
                     Cue : constant S.Fishing_Work :=
                       (case V.State.Doing is
                           when A.Taking | A.Picking_Up => S.Take_Rod,
                           when A.To_Bank | A.Returning | A.To_Lake | A.To_Door | A.To_Hooks => S.Carry_Rod,
                           when A.Hanging => S.Give_Catch,
                           when A.Casting => S.Cast_Line,
                           when A.Watching => S.Hold_Line,
                           when A.Reeling_In | A.Landing => S.Retrieve_Line,
                           when A.Delivering =>
                             (if Doing (I) = Putting_Down then S.Give_Catch else S.Carry_Rod),
                           when A.Putting_Back => S.Return_Rod,
                           when others => S.No_Fishing);
                  begin
                     --  The hand lets go at Catch_Transfer. From there to
                     --  the tick they are counted the pair falls to the
                     --  pile (Show_Stockpiles).
                     S.Work_Rod (Serf_Of (I), Cue, V.Progress, V.Target, V.Base, Pole, V.Catch, V.Lake_Fish, V.Raise_By);
                  end;
               end if;
               if Talk.Active then
                  Castle.Serfs.Converse (Serf_Of (I), Talk.Partner, Talk.Speaking, Talk.Phase);
               end if;
               if Rack.Shipment.Hand = I and then Rack.Action = Assembling then
                  Castle.Serfs.Raise_Rack (Serf_Of (I), Rack_Frame (Rack), Rack_Fold (Rack));
               elsif Boards and then Rack.Action /= Bearing then
                  declare
                     D : constant Vec3 := Rack.Place - Where (I);
                     Inward : constant Vec3 := (if D.X ** 2 + D.Y ** 2 < 0.001 then Rack.Shipment.Target.X
                                                else Normalize ((D.X, D.Y, 0.0)));
                  begin
                     Castle.Serfs.Work_With_Pack
                       (Serf_Of (I), Inward, Rack.Place, Rack.Turn, Castle.Caravan.Rack_Half_Width (Rack.Shipment.Next),
                        Rack.Progress, Stowing => Rack.Action = Lowering,
                        Cart_Z => (if Rack.From_Cart then Cart_Of (2).At_P.Z else -1.0), Rim_Clearance => 0.16);
                  end;
               elsif not Boards and then Braced and then Bale.Phase /= Carry_Pack then
                  declare
                     C : constant Cart_View := Cart_Of (Baggage_Cart);
                     Across : constant Vec3 := (-Sin (C.Turn), Cos (C.Turn), 0.0);
                     Inward : constant Vec3 :=
                       (if Bale.From_Rack then
                           (if Dot (Where (I) - C.At_P, Across) > 0.0 then Across * (-1.0) else Across)
                        else Normalize ((Bale.Place.X - Where (I).X, Bale.Place.Y - Where (I).Y, 0.0)));
                     Down : constant Boolean := Bale.Phase = Set_Pack;
                  begin
                     Castle.Serfs.Work_With_Pack
                       (Serf_Of (I), Inward, Bale.Place, Bale.Turn, Castle.Caravan.Grip (Bale.Kind),
                        (if Down then Bale.Progress / Castle.Caravan.Lowering (Bale.Kind) else Bale.Progress),
                        Stowing => Down, Cart_Z => (if Bale.From_Rack then C.At_P.Z else -1.0));
                  end;
               end if;
               At_Cart_Side (I);
               At_Stack (I);
               At_Workshop_Rack (I);
               if Shaft_Grips and then Drawn > 0 then
                  declare
                     C : constant Cart_View := Cart_Of (Drawn);
                  begin
                     Castle.Serfs.Hold_Shafts (Serf_Of (I), C.At_P, C.Turn, C.Swung);
                  end;
               end if;
               if Handling_At (I) > 0 or else (Aloft (I) and then Ladder_Site (I) > 0) then
                  declare
                     Moving : constant Boolean := Handling_At (I) > 0;
                     H : constant Positive := (if Moving then Handling_At (I) else Ladder_Site (I));
                     L : Ladder_View := Ladder_At (H);
                     Yaw : Float := 0.0;
                  begin
                     L.Top := Eave_Seat (H, L).Top;
                     --  The ladder and the builder must turn exactly once.
                     if not House_Turns (H).People then
                        Through_Turn (H, L.Foot, Yaw);
                        Through_Turn (H, L.Top, Yaw);
                     end if;
                     Castle.Serfs.Perch (Serf_Of (I), Shown_At (I).Z - Where (I).Z, L.Foot, L.Top,
                                         (if Climbing and not Moving then Climb_Phase (I) else -1.0),
                                         (if Moving then Ladder_Lift (I) else -1.0));
                  end;
               elsif Ladder_Handling and then Carrying (I) = Ladder then
                  Castle.Serfs.Perch (Serf_Of (I), 0.0, Hoist => 0.0);
               else
                  Castle.Serfs.Perch (Serf_Of (I), 0.0);
               end if;
               if Moving_Bay then
                  Castle.Serfs.Carry_Scaffold (Serf_Of (I), Scaffold_Bearing (I), Scaffold_Held (I), Scaffold_Stride (I));
               else
                  Castle.Serfs.On_Scaffold (Serf_Of (I), Scaffold_Of (I), Scaffold_Phase (I), Scaffold_Opening (I),
                                            Scaffold_Offset (I), Scaffold_Walking (I));
               end if;
               --  (within the walls of a house drawn turned: drawn through its turn)
               --  (and its builder at work about it, within a few steps of its walls)
               declare
                  K    : Natural := Castle.Colony.House_On (Where (I).X, Where (I).Y);
                  Part : Float := 1.0;
               begin
                  --  (one who is no builder of a storehouse being built, crossing its floor as it stands: drawn
                  --  where it walks.  Through its turn it was carried five metres aside and back in the crossing.)
                  if Castle.Serfs.Turn_Paced and then K in 1 .. Castle.Colony.House_Count
                    and then Castle.Colony.Site_Of (I) /= K and then Castle.Colony.House_At (K).Yard_Turned
                  then
                     K := 0;
                  end if;
                  if Job.Resident > 0 then
                     K := Mat.Turn;
                  elsif With_Bay then
                     K := 0;  --  bay, route and wall are already in the drawn frame
                  elsif Handling_At (I) > 0 then
                     K := Handling_At (I);
                  elsif Climbing and then Aloft (I) then
                     K := Ladder_Site (I);
                  elsif K = 0 and then Castle.Colony.Site_Of (I) in 1 .. Castle.Colony.House_Count then
                     declare
                        V : constant Castle.Colony.House_View := Castle.Colony.House_At (Castle.Colony.Site_Of (I));
                        C : constant Vec3 := (V.Corner (1) + V.Corner (3)) * 0.5;
                        R : constant Float :=
                          0.5 * Sqrt ((V.Corner (3).X - V.Corner (1).X) ** 2 + (V.Corner (3).Y - V.Corner (1).Y) ** 2);
                        D : constant Float := Sqrt ((Where (I).X - C.X) ** 2 + (Where (I).Y - C.Y) ** 2);
                     begin
                        if D <= R + 3.0 then
                           K := Castle.Colony.Site_Of (I);
                        elsif V.Yard_Turned and then Castle.Serfs.Turn_Paced then
                           --  (further off, as much of it as keeps it at a walk: Part_Out)
                           Part := Part_Out (House_Turns (Castle.Colony.Site_Of (I)).Radians, D - (R + 3.0),
                                             R + 3.0
                                             + Sqrt ((C.X - House_Turns (Castle.Colony.Site_Of (I)).Pivot.X) ** 2
                                                     + (C.Y - House_Turns (Castle.Colony.Site_Of (I)).Pivot.Y) ** 2));
                           if Part > 0.0 then
                              K := Castle.Colony.Site_Of (I);
                           else
                              Part := 1.0;
                           end if;
                        elsif V.Yard_Turned and then D < R + 3.0 + Ease_M then
                           K := Castle.Colony.Site_Of (I);
                           Part := 1.0 - (D - (R + 3.0)) / Ease_M;
                           Part := Part * Part * (3.0 - 2.0 * Part);          --  (eased at both ends)
                        end if;
                     end;
                  end if;
                  --  (at work at, or on its way to, a block of the stable's building beside a path at 45 degrees,
                  --  before it is walked where it is drawn: drawn through its turn, all of it within three
                  --  metres of the block, less and less over Ease_M further off, as a storehouse's builder is)
                  --  (**Kept at it between its bouts**, Stable_Kept: one drawn so stays so, with no block of its own,
                  --  for as long as it is within that reach of the building's blocks as they stand, and its turn
                  --  goes by how far it is from them, not from the block in hand: without it a builder was drawn
                  --  where the colony has it for the fifth of a second between two bouts, some five metres off,
                  --  and back; and part of the way off whenever its next block lay further along the building)
                  --  (a house that turns nobody, its own builder near it or one crossing its floor, is no reason
                  --  to draw a builder of the stable as it stands)
                  if Stable_Kept and then K in 1 .. Castle.Colony.Max_Houses
                    and then not (House_Turns (K).Radians /= 0.0 and then House_Turns (K).People)
                  then
                     K := 0;
                     Part := 1.0;
                  end if;
                  if K = 0 and then not With_Bay then
                     declare
                        Spot : Vec3;
                        At_It : constant Boolean := Castle.Colony.Stable_Work_At (I, Spot);
                     begin
                        if not Stable_Kept then
                           if At_It then
                              declare
                                 D : constant Float := Sqrt ((Where (I).X - Spot.X) ** 2 + (Where (I).Y - Spot.Y) ** 2);
                              begin
                                 if D <= 3.0 then
                                    K := Stable_K;
                                 elsif D < 3.0 + Ease_M then
                                    K := Stable_K;
                                    Part := 1.0 - (D - 3.0) / Ease_M;
                                    Part := Part * Part * (3.0 - 2.0 * Part);
                                 end if;
                              end;
                           end if;
                        elsif House_Turns (Stable_K).Radians /= 0.0 and then House_Turns (Stable_K).People
                          and then (At_It or else Stable_Held (I))
                        then
                           declare
                              --  (from the box its blocks stand in: Stable_Box, Show_Turns)
                              Dx : constant Float :=
                                Float'Max (0.0, Float'Max (Stable_Box (1) - Where (I).X, Where (I).X - Stable_Box (3)));
                              Dy : constant Float :=
                                Float'Max (0.0, Float'Max (Stable_Box (2) - Where (I).Y, Where (I).Y - Stable_Box (4)));
                              D  : constant Float := Sqrt (Dx * Dx + Dy * Dy);
                           begin
                              if D <= 3.0 then
                                 K := Stable_K;
                              elsif Castle.Serfs.Turn_Paced then
                                 Part := Part_Out (House_Turns (Stable_K).Radians, D - 3.0, Stable_Rho);
                                 if Part > 0.0 then
                                    K := Stable_K;
                                 else
                                    Part := 1.0;
                                 end if;
                              elsif D < 3.0 + Ease_M then
                                 K := Stable_K;
                                 Part := 1.0 - (D - 3.0) / Ease_M;
                                 Part := Part * Part * (3.0 - 2.0 * Part);
                              end if;
                              Stable_Held (I) := K = Stable_K;
                           end;
                        else
                           Stable_Held (I) := False;
                        end if;
                     end;
                  end if;
                  if K in House_Turns'Range and then House_Turns (K).Radians /= 0.0 and then House_Turns (K).People then
                     Castle.Serfs.Turn_About (Serf_Of (I), House_Turns (K).Pivot, House_Turns (K).Radians * Part);
                     Turned_In (I) := K;
                     Turned_Part (I) := Part;
                  else
                     Castle.Serfs.Turn_About (Serf_Of (I), (0.0, 0.0, 0.0), 0.0);
                     Turned_In (I) := 0;
                     Turned_Part (I) := 1.0;
                  end if;
               end;
               --  Camp sleepers face the fire. Straw supports sleepers
               --  in houses, bunks and tents whichever way they face.
               if Doing (I) = Sleeping then
                  declare
                     P : constant Bed_View := Sleeping_Place (I);
                     Top : constant Float := Castle.Props.Sleeper_Top (P.Made, P.Feet, Where (I));
                  begin
                     Castle.Serfs.Lie_Facing
                       (Serf_Of (I), P.By_Fire, Castle.Colony.Camp, Pallet_Top => Top,
                        Tuck_M => (if Top >= 0.0 then P.Tuck_M else 0.0));
                  end;
               else
                  Castle.Serfs.Lie_Facing (Serf_Of (I), False);
               end if;
            end if;
         end;
      end loop;
      --  A receiver with a higher number may have just spawned.
      for I in 1 .. Members loop
         declare
            To_Hand : constant Natural := Castle.Colony.Passes_To (I);
         begin
            if To_Hand in 1 .. Members and then Serf_Of (I) > 0 and then Serf_Of (To_Hand) > 0 then
               Castle.Serfs.Pass_Thatch (Serf_Of (I), Serf_Of (To_Hand));
            end if;
         end;
      end loop;
   end Show_Members;

   procedure Show_Deer is separate;

   --  The colony's horses (the arrival): an animal each, in its coat, told each frame where the colony
   --  has it; standing and in nobody's hand, it grazes (Lead_In_Hand).
   Horse_Anim : array (1 .. Castle.Colony.Max_Horses) of Natural := [others => 0];
   procedure Show_Horses is
      Winter : constant Boolean := Force_Winter
        or else Castle.Climate."=" (Castle.Climate.Season_Of (Castle.Climate.Day_Of_Year (Game_Clock)),
                                    Castle.Climate.Winter);
   begin
      if not Castle.Colony.Placed then
         return;
      end if;
      for K in 1 .. Castle.Colony.Horse_Count loop
         declare
            H : constant Castle.Colony.Horse_View := Castle.Colony.Horse (K);
         begin
            if H.Here then
               if Horse_Anim (K) = 0 then
                  Horse_Anim (K) := Castle.Animals.Spawn_Horse
                    (Castle.Horses.Coat'Val (H.Coat mod 4), H.At_P, H.Turn, Castle.Hash.Derive (Seed, U64 (600 + K)),
                     Winter, Harnessed => H.Cart /= 0);
               end if;
               if Horse_Anim (K) > 0 then
                  Castle.Animals.Set_Winter (Horse_Anim (K), Winter);
                  Castle.Animals.Drive (Horse_Anim (K), H.At_P,
                                        (if H.Cart = 0 and then H.Rider = 0 and then (if Lead_In_Hand then not H.In_Hand else H.Led_By = 0)
                                         then Castle.Deer.Graze else Castle.Deer.Idle),
                                        Face => (if H.Tied_To > 0 then H.Knot - H.At_P else (0.0, 0.0, 0.0)),
                                        Harnessed => H.Cart /= 0);
               end if;
            end if;
         end;
      end loop;
   end Show_Horses;

   --  Use the same solved horse for the seat and the tack. The head
   --  moves independently when chewing or turning to look.
   procedure Show_Riders (Tack : Boolean) is
      use Castle.Bodies, Castle.Poses;
   begin
      for K in Castle.Colony.Max_Carts + 1 .. Castle.Colony.Horse_Count loop
         declare
            use type Castle.Colony.Saddle_Place;
            S : constant Castle.Colony.Saddle_View := Castle.Colony.Saddle_Of (K);
            Up : constant Vec3 := (0.0, 0.0, 1.0);
         begin
            if S.Place = Castle.Colony.On_Arm and then Tack then
               Castle.Props.Put_Stored_Saddle
                 ((Cross (S.Outward, Up), S.Outward, Up, S.Wall), Lord => K = Castle.Colony.Max_Horses);
            elsif S.Place = Castle.Colony.Under_Rider and then Horse_Anim (K) /= 0 then
               declare
                  H : constant Castle.Colony.Horse_View := Castle.Colony.Horse (K);
                  A : constant Natural := Serf_Of (H.Rider);
                  D : constant Float := Castle.Colony.Dismount (H.Rider);
                  F : constant Castle.Poses.Frames := Castle.Animals.Frames_Of (Horse_Anim (K));
                  B : constant Frame := Castle.Riding.Saddle (F (Pelvis));
               begin
                  if Tack then
                     Castle.Props.Put_Saddle
                       (B, F (Head), (if A = 0 then F else Castle.Serfs.Frames_Of (A)),
                        A > 0, K = Castle.Colony.Max_Horses, D);
                  elsif A > 0 then
                     Castle.Serfs.Ride (A, B, Castle.Colony.Where (H.Rider), D);
                  end if;
               end;
            end if;
         end;
      end loop;
   end Show_Riders;

   --  The colony as the command line asks for it, once the ground is loaded.
   procedure Script_Colony is
   begin
      Castle.Scenario.Apply (Scn, Seed);
   end Script_Colony;

   --  The top of the block a ray hit: where a click on the ground lands.
   function Ground_Point (H : Castle.World_Blocks.Hit) return Vec3 is
     (((Float (H.X) + 0.5) * 0.25, (Float (H.Y) + 0.5) * 0.25, Float (H.Z + 1) * 0.25));

   --  N props L stacked at Centre lying along Turn: rows of Across side by
   --  side Gap apart, each row Rise above the one under it with one fewer
   --  in it, four rows at most.
   procedure Prop_Stack (L : Castle.Figures.Look_Id; Centre : Vec3; Turn : Float; N, Across : Positive;
                         Gap, Rise : Float; Rows : Positive := 4; Straight : Boolean := False) is
      Side_V : constant Vec3 := (-Sin (Turn), Cos (Turn), 0.0);
      Left   : Natural := N;
      Row    : Natural := 0;
   begin
      while Left > 0 and then Row < Rows loop
         declare
            In_Row : constant Positive := (if Straight then Across else Integer'Max (1, Across - Row));
            Here   : constant Natural := Natural'Min (Left, In_Row);
         begin
            for J in 0 .. Here - 1 loop
               Castle.Props.Put (L, Centre + Side_V * (Gap * (Float (J) - Float (In_Row - 1) / 2.0))
                                    + (0.0, 0.0, Rise * Float (Row)),
                                 Turn + 0.04 * Float ((J * 7 + Row * 3) mod 5 - 2));
            end loop;
            Left := Left - Here;
            Row := Row + 1;
         end;
      end loop;
   end Prop_Stack;

   procedure Log_Stack (Centre : Vec3; Turn : Float; N, Across : Positive; Rows : Positive := 4;
                        Straight : Boolean := False) is
   begin
      Prop_Stack (Castle.Props.Log, Centre, Turn, N, Across, 0.21, 0.19, Rows, Straight);
   end Log_Stack;

   --  N small things on a cell: a grid of Per_Side x Per_Side, Gap apart,
   --  in layers Rise apart (Rise 0: one layer).
   procedure Prop_Grid (L : Castle.Figures.Look_Id; Centre : Vec3; N, Per_Side : Positive; Gap, Rise : Float;
                        Turn : Float := 0.0; Most_Layers : Positive := 3) is
      K : Natural := 0;
      Layers : constant Positive := (if Rise > 0.0 then Most_Layers else 1);
      Ct : constant Float := Cos (Turn);
      St : constant Float := Sin (Turn);
   begin
      for Layer in 0 .. Layers - 1 loop
         for A in 0 .. Per_Side - 1 loop
            for C in 0 .. Per_Side - 1 loop
               exit when K >= N;
               declare
                  Off : constant Float := Float (Per_Side - 1) / 2.0;
                  J   : constant Float := 0.03 * Float ((A * 5 + C * 3 + Layer * 7) mod 5 - 2);
               begin
                  declare
                     Dx : constant Float := Gap * (Float (A) - Off) + J;
                     Dy : constant Float := Gap * (Float (C) - Off) - J;
                  begin
                     Castle.Props.Put (L, Centre + (Dx * Ct - Dy * St, Dx * St + Dy * Ct, Rise * Float (Layer)),
                                       Turn + 0.5 * Float ((A + 2 * C + Layer) mod 4));
                  end;
                  K := K + 1;
               end;
            end loop;
         end loop;
      end loop;
   end Prop_Grid;

   function Season_Winter return Boolean is
     (Force_Winter or else Castle.Climate."=" (Castle.Climate.Season_Of (Castle.Climate.Day_Of_Year (Game_Clock)),
                                               Castle.Climate.Winter));

   --  A deer lying on its side at Ground, its spine along Turn, legs out.
   procedure Lying_Deer (Ground : Vec3; Turn : Float; C : Castle.Deer.Class) is
      D   : constant Castle.Deer.Dims := Castle.Deer.Dims_Of (C);
      Fw  : constant Vec3 := (Cos (Turn), Sin (Turn), 0.0);
      Rt  : constant Vec3 := (Fw.Y, -Fw.X, 0.0);
      Mid : constant Vec3 := Ground + (0.0, 0.0, 0.16 * D.Size);
      P   : Castle.Deer.Pose;
      F   : Castle.Poses.Frames;
      Ok  : Castle.Deer.Leg_Flags;
   begin
      P.Hips := Mid - Fw * (0.5 * D.Spine);
      P.Shoulders := Mid + Fw * (0.5 * D.Spine);
      P.Roll := 1.5708;                       --  on its right side
      P.Neck := 1.5;                          --  stretched out along the ground
      for L in Castle.Deer.Leg loop
         declare
            Root : constant Vec3 := (if Castle.Deer.Is_Fore (L) then P.Shoulders else P.Hips);
            Len  : constant Float := 0.85 * (if Castle.Deer.Is_Fore (L) then D.Fore_Upper + D.Fore_Lower
                                             else D.Hind_Upper + D.Hind_Lower);
         begin
            P.Hoof (L) := (Root.X - Rt.X * Len, Root.Y - Rt.Y * Len, Ground.Z + 0.06)
              + Fw * ((if Castle.Deer.Is_Left (L) then 0.08 else -0.08) * D.Size);
         end;
      end loop;
      Castle.Deer.Solve (D, P, F, Ok);
      Castle.Figures.Add (Castle.Figures.Look_Id (Castle.Animals.Look (C, Season_Winter)), F);
   end Lying_Deer;

   --  A deer across serf S's shoulders, its legs and head hanging.
   procedure Carried_Deer (S : Positive; C : Castle.Deer.Class) is
      D   : constant Castle.Deer.Dims := Castle.Deer.Dims_Of (C);
      F   : Castle.Poses.Frames;
      Ok  : Castle.Deer.Leg_Flags;
   begin
      Castle.Deer.Solve (D, Castle.Serfs.Deer_Across (S, C), F, Ok);
      Castle.Figures.Add (Castle.Figures.Look_Id (Castle.Animals.Look (C, Season_Winter)), F);
   end Carried_Deer;

   --  A load on serf S's off shoulder: a log, a sheaf, a sack or a ladder.  As it was, each
   --  rested where Log_Rest says, the ladder lying flat 5 cm over it; with Castle.Serfs.Loads_Clear,
   --  each out from the head by its half width, the ladder on its edge, its lower rail on the shoulder.
   procedure Shoulder_Load (S : Positive; L : Lineup_Load; Share : Float := 1.0;
                            Pack : Castle.Props.Sack_Load := Castle.Props.Bagged) is
      H     : constant Float := Castle.Serfs.Heading (S);
      Clear : constant Boolean := Castle.Serfs.Loads_Clear and then Castle.Bodies.Reference_Body;
      --  (half its width across the shoulder: a log 20 cm thick, a sheaf 25, a sack 35, a ladder's rail 6)
      Half  : constant Float := (case L is when Log | Sheaf | Sack => Grip_Half (L),
                                           when others => 0.03);
      Rest  : constant Vec3 :=
        (if L = Sack then Castle.Serfs.Log_Rest (S, Half, Castle.Props.Sack_Half_Length)
         else Castle.Serfs.Log_Rest (S, Half));
   begin
      if L = Sheaf and then Share > 0.0 and then Share < 1.0 then
         declare
            Scale : constant Float := Sqrt (Share);
            Fw : constant Vec3 := (Cos (H), Sin (H), 0.0);
            Up : constant Vec3 := (0.0, 0.0, 1.0);
         begin
            Castle.Props.Put_In (Castle.Props.Sheaf, (Fw, Cross (Up, Fw) * Scale, Up * Scale, Rest));
         end;
      elsif L = Ladder and then Clear then
         declare
            Fw : constant Vec3 := (Cos (H), Sin (H), 0.0);
            Up : constant Vec3 := (0.0, 0.0, 1.0);
         begin
            Castle.Props.Put_In (Castle.Props.Ladder, (X => Fw, Y => Up, Z => Cross (Fw, Up),
                                                       O => Rest + Up * (0.2 + Half)));
         end;
      else
         Castle.Props.Put ((case L is
                               when Log => Castle.Props.Log, when Sack => Castle.Props.Sack (Pack),
                               when Ladder => Castle.Props.Ladder, when others => Castle.Props.Sheaf),
                           Rest + (if L = Ladder then (0.0, 0.0, 0.05) else (0.0, 0.0, 0.0)), H);
      end if;
   end Shoulder_Load;

   --  A row put to work with no colony (--lineup-does): what each works at, where the colony
   --  would give it a spot (a tree's trunk a step off, a bush's or a heap's middle half a metre off,
   --  the pot from beside the fire, a deer three metres off), and what stands there to be worked at
   --  or sat on (the pot, a seat), and what each carries (--lineup-carries), drawn as the colony's
   --  are (Show_Stockpiles).  Where its feet stood when the work began, so that a serf leaning to
   --  its work does not draw the spot after it.
   Lineup_Feet : array (1 .. Castle.Serfs.Max_Serfs) of Vec3 := [others => (0.0, 0.0, 0.0)];
   Lineup_Face : array (1 .. Castle.Serfs.Max_Serfs) of Float := [others => 0.0];
   Lineup_Set  : Boolean := False;
   function Lineup_Spot (I : Positive) return Vec3 is
   begin
      if not Lineup_Set then
         for K in 1 .. Natural'Min (Lineup_N, Castle.Serfs.Count) loop
            Lineup_Feet (K) := Castle.Serfs.Where (K);
            Lineup_Face (K) := Castle.Serfs.Heading (K);
         end loop;
         Lineup_Set := True;
      end if;
      declare
         P  : constant Vec3 := Lineup_Feet (I);
         Fw : constant Vec3 := (Cos (Lineup_Face (I)), Sin (Lineup_Face (I)), 0.0);
      begin
         return (case Lineup_Does is
                    when Castle.Serfs.Pick => P + Fw * 0.5 + (0.0, 0.0, 0.5),
                    when Castle.Serfs.Put_Down => P + Fw * 0.5,
                    when Castle.Serfs.Chop => P + Fw * 0.9 + (0.0, 0.0, 0.7),
                    when Castle.Serfs.Stir => P + Fw * 0.95 + (0.0, 0.0, 0.5),
                    when Castle.Serfs.Eat => P + Fw * 0.95 + (0.0, 0.0, 0.45),
                    when Castle.Serfs.Sit_Eat => P + Fw * 1.6 + (0.0, 0.0, 0.3),
                    when Castle.Serfs.Dig => P + Fw * 0.6,
                    when others   => P + Fw * 3.0 + (0.0, 0.0, 0.7));
      end;
   end Lineup_Spot;

   --  Set a sheltered pile in front of each worker with the same
   --  approach and piece positions as the yard. One second to lift,
   --  half a second to hold, one to put it back, half a second to rest.
   function Lineup_Phase return Float is
     (Float'Min (1.0, (if Lineup_Time < 1.5 then Lineup_Time else Lineup_Time - 1.5)));

   function Lineup_Ties (B : Castle.Piles.Bed) return Castle.Piles.Ties is
     (Castle.Piles.Untie (B, Lineup_Stack, Lineup_Straw, Castle.Colony.Carry_Limit (Castle.Colony.Straw),
                          (if Lineup_Time < 1.5 then 1.0 - Lineup_Phase else Lineup_Phase)));

   function Lineup_Bed (I : Positive) return Castle.Piles.Bed is
      P : constant Vec3 := Lineup_Feet (I);
      A : constant Float := Lineup_Face (I);
      Fw : constant Vec3 := (Cos (A), Sin (A), 0.0);
      B : Castle.Piles.Bed := (P, A, 1.0, 1.0, True);
      Piece : constant Castle.Poses.Frame :=
        (if Lineup_Straw > 0 then Castle.Piles.Upright
           (Castle.Piles.Place (B, Castle.Piles.Sheaves,
              (Lineup_Stack - 1) / Castle.Colony.Carry_Limit (Castle.Colony.Straw) + 1))
         else Castle.Piles.Place (B, Castle.Piles.Logs, Lineup_Stack));
   begin
      B.Centre := P + (P - Castle.Piles.Stand (Piece, P.Z, Fw, Castle.Serfs.Dominant (I)));
      return B;
   end Lineup_Bed;

   procedure Show_Lineup_Things is
      use type Castle.Serfs.Motion_Kind;
   begin
      for I in 1 .. Natural'Min (Lineup_N, Castle.Serfs.Count) loop
         declare
            Spot : constant Vec3 := Lineup_Spot (I);
            P    : constant Vec3 := Lineup_Feet (I);
            H    : constant Float := Castle.Serfs.Heading (I);
         begin
            if Lineup_Straw > 0 then
               Still_Tied (Lineup_Bed (I), Lineup_Ties (Lineup_Bed (I)));
               Castle.Props.Put_In (Castle.Props.Sheaf, Castle.Serfs.Rail_Load (I));
            elsif Lineup_Stack > 0 then
               Castle.Piles.Put (Lineup_Bed (I), Castle.Piles.Logs, Lineup_Stack - 1);
               Castle.Props.Put_In (Castle.Props.Log, Castle.Serfs.Rail_Load (I));
            elsif Lineup_Does = Castle.Serfs.Stir then
               Castle.Props.Put (Castle.Props.Pot (True), (Spot.X, Spot.Y, P.Z + 0.5), 0.0);
            elsif Lineup_Does = Castle.Serfs.Sit_Eat then
               Castle.Props.Put (Castle.Props.Seat, P, Lineup_Face (I) + 1.5708);
            end if;
            case (if Lineup_Stack > 0 then Nothing else Lineup_Carries) is
               when Nothing => null;
               when Buckets =>
                  for Sd in Castle.Bodies.Side loop
                     Castle.Props.Put (Castle.Props.Bucket, Castle.Serfs.Hand_At (I, Sd) - (0.0, 0.0, 0.27), H);
                  end loop;
               when Deer =>
                  Carried_Deer (I, Castle.Deer.Class'Val (I mod 4));
               when Bowl =>
                  if Castle.Serfs.Bowls then
                     Castle.Props.Put (Castle.Props.Bowl (Stew => True), Castle.Serfs.Bowl_Rest (I), H);
                  end if;
               when Log | Sheaf | Sack | Ladder =>
                  Shoulder_Load (I, Lineup_Carries);
            end case;
         end;
      end loop;
   end Show_Lineup_Things;

   --  An arrow in flight (on a shallow arc) or stuck in the ground.
   procedure Show_Arrow (A : Castle.Colony.Arrow_View) is
      Way : constant Vec3 := A.To - A.From;
      L   : constant Float := Float'Max (0.01, Sqrt (Dot (Way, Way)));
      T   : constant Float := A.Flight;
      Arc : constant Float := 0.04 * L;       --  how high it rises over the way
      Pt  : constant Vec3 := A.From + Way * T + (0.0, 0.0, 4.0 * Arc * T * (1.0 - T));
      --  its heading: along the way, pitched by the arc (steeper stuck in the ground)
      Rise : constant Float := (if A.Stuck and then T >= 1.0 then -0.6 * L else 4.0 * Arc * (1.0 - 2.0 * T));
      Dir0 : constant Vec3 := (Way.X / L, Way.Y / L, (Way.Z + Rise) / L);
      Dir  : constant Vec3 := Dir0 * (1.0 / Float'Max (0.01, Sqrt (Dot (Dir0, Dir0))));
      X0   : constant Vec3 := (Dir.Y, -Dir.X, 0.0);
      X    : constant Vec3 := X0 * (1.0 / Float'Max (0.01, Sqrt (Dot (X0, X0))));
      Z    : constant Vec3 := (-Dir.X, -Dir.Y, -Dir.Z);
      Y    : constant Vec3 := Cross (Z, X);
      Tip  : constant Vec3 := (if A.Stuck and then T >= 1.0 then A.To + Dir * 0.25 else Pt);
      Fr   : constant Castle.Poses.Frame := (X => X, Y => Y, Z => Z, O => Tip - Dir * 0.7);
   begin
      if not A.Stuck and then T >= 1.0 then
         return;                              --  it struck home
      end if;
      Castle.Figures.Add (Castle.Props.Arrow, [others => Fr]);
   end Show_Arrow;

   --  How well the camp's fire burns, 0 .. 1: it sinks as the wood on it
   --  runs out, and on through its dying down; and how far through that it is.
   function Camp_Heat return Float is (Castle.Colony.Camp_State.Heat);
   function Camp_Dying return Float is
     (if Castle.Colony.Camp_State.Dying
      then 1.0 - Castle.Colony.Camp_State.Ember_H / Castle.Colony.Die_Down_Hours else 0.0);
   function Camp_Alight return Boolean is (Castle.Colony.Camp_State.Burning or else Castle.Colony.Camp_State.Dying);

   --  The camp (its ground is shown with the other zones').  Being built:
   --  the stones and the wood brought for its hearth so far, lying where it
   --  will stand.  Built: a ring of stones round the fire's bed (glowing
   --  coals, or ash when it is out), the fire while it burns (Castle.Fire:
   --  flames, sparks, smoke), the crossbar and the pot over it.  Either way
   --  the seat logs laid, and the firewood stacked in its south-east corner.
   procedure Show_Camp is
      use Castle.Colony;
      C : constant Vec3 := Camp;
      S : constant Camp_View := Camp_State;
      function G (X, Y : Float) return Vec3 is
         Z : constant Float := Castle.Nav.Surface_Z (X, Y);
      begin
         return (X, Y, (if Z >= 0.0 then Z else C.Z));
      end G;
   begin
      if not S.Built then
         declare
            Ct : constant Float := Cos (Camp_Turn);
            St : constant Float := Sin (Camp_Turn);
         begin
            if S.Stones > 0 then
               Prop_Grid (Castle.Props.Stone, G (C.X - 0.35 * Ct, C.Y - 0.35 * St), S.Stones, 2, 0.24, 0.15, Camp_Turn);
            end if;
            if S.Frame > 0 then
               Log_Stack (G (C.X + 0.45 * Ct, C.Y + 0.45 * St), Camp_Turn + Ada.Numerics.Pi / 2.0, S.Frame, 3);
            end if;
         end;
      else
         for K in 0 .. 9 loop
            declare
               A : constant Float := 2.0 * Ada.Numerics.Pi * Float (K) / 10.0;
            begin
               Castle.Props.Put (Castle.Props.Stone, G (C.X + 0.42 * Cos (A), C.Y + 0.42 * Sin (A)),
                                 A + Ada.Numerics.Pi / 2.0);
            end;
         end loop;
         Castle.Props.Put ((if Camp_Alight then Castle.Props.Embers else Castle.Props.Ashes), C, 0.3);
         if Camp_Alight then
            Castle.Fire.Show (C, Camp_Heat, Flame_T, Wind_Now, Dying => Camp_Dying);
         end if;
         Castle.Props.Put (Castle.Props.Crossbar, C, Camp_Turn);
         Castle.Props.Put (Castle.Props.Pot (S.Stew > 0 or else S.In_Pot > 0), C + (0.0, 0.0, 0.5), 0.0);
      end if;
      for K in 1 .. S.Seats loop
         Castle.Props.Put (Castle.Props.Seat, Seat_Log (K), Seat_Turn (K));
      end loop;
      if S.Logs > 0 then
         Log_Stack (Firewood_Place, Camp_Turn, S.Logs, 2);
      end if;
   end Show_Camp;

   --  The lumber yards' campfires (Castle.Colony.Yard_Fire; John, 2026-12-09: "a little campfire").
   --  Being built: the stone and the logs brought for it so far, lying at its place (four stones drawn
   --  to one of rock).  Standing: a ring of eight stones, smaller than the square's, with embers or ashes
   --  in it and its flames while it burns or dies down, lower than the square's (Yard_Flame of its heat:
   --  the drawing is the build's own).
   Yard_Flame : constant := 0.6;
   Yard_Ring  : constant := 0.34;
   function Yard_Alight (F : Castle.Colony.Yard_Fire_View) return Boolean is (F.Built and then (F.Burning or else F.Dying));
   function Yard_Dying (F : Castle.Colony.Yard_Fire_View) return Float is
     (if F.Dying then 1.0 - F.Ember_H / Castle.Colony.Die_Down_Hours else 0.0);
   procedure Show_Fields is
      use Castle.Colony;
      package A renames Castle.Arable;
      package P renames Castle.Props;
      package CF renames Castle.Figures;
      Plots : P.Field_List (1 .. Zone_Count * A.Number'Last);
      Shown : Natural := 0;
      Clumps : CF.Placements (1 .. 160);
      Scattered : Natural := 0;

      function Soil_Height (At_P : Vec3) return Float is
         X : constant Integer := Integer (Float'Floor (At_P.X * 4.0));
         Y : constant Integer := Integer (Float'Floor (At_P.Y * 4.0));
         Z : constant Integer := Integer (Castle.Nav.Surface_Z (At_P.X, At_P.Y) * 4.0);
      begin
         if Z > 0 then
            for R in reverse Z - 2 .. Z loop
               --  As in the mesher, grass missed by a stroke in an old
               --  save still supports a clod or plant in the worked bed.
               if Material_At (X, Y, R) in Dirt | Grass
                 and then Material_At (X, Y, R + 1) in Air | Tall_Grass | Wild_Grain | Wild_Vegetables
               then
                  return Float (R + 1) * 0.25;
               end if;
            end loop;
         end if;
         return 0.0;
      end Soil_Height;

      procedure Dressing (S : A.Strip) is
         --  Keep each clod on one actual quarter-metre column. Scatter
         --  in world space so the marks stay put as the plough passes.
         function Centre (V, H : Float) return Float is
           ((Float'Floor (4.0 * V + 1.6 * (H - 0.5)) + 0.5) * 0.25);
      begin
         --  Tillage reverses at each end of the strip. A dressed bay
         --  spans several rows, not a run of consecutive plough strokes.
         for K in S.Bed.Turned .. A.Area (S) - 1 loop
            exit when Scattered = Clumps'Length;
            if S.Dressed (A.Section (S, K)) then
               declare
                  Q : Vec3 := A.Row_Centre (S, K);
                  X : constant Integer := Integer (Q.X * 4.0);
                  Y : constant Integer := Integer (Q.Y * 4.0);
                  Way : constant A.Bearing := 2 * ((X + 3 * Y + K) mod 4);
                  Size : constant Float := 0.56 + 0.44 * Unit_2 (721, X, Y);
               begin
                  Q.X := Centre (Q.X, Unit_2 (722, X, Y));
                  Q.Y := Centre (Q.Y, Unit_2 (723, X, Y));
                  if Unit_2 (724, X, Y) < 0.42 and then A.Patch_At (S, Q) = K
                    and then (Q.X - Cam.X) ** 2 + (Q.Y - Cam.Y) ** 2 <= 32.0 ** 2
                  then
                     Q.Z := Soil_Height (Q);
                     if Q.Z > 0.0 then
                        Scattered := Scattered + 1;
                        Clumps (Scattered) := (A.Along (Way) * Size, A.Across (Way) * Size, (0.0, 0.0, Size), Q);
                     end if;
                  end if;
               end;
            end if;
         end loop;
      end Dressing;

      procedure Mark (S : A.Strip; Work : A.Plan) is
         Tag : constant P.Field_Tag :=
           (case Work is
               when A.Quick_Vegetables | A.Growing_Roots | A.Lift_Roots => P.Garden,
               when A.Spring_Grain | A.Autumn_Grain | A.Growing_Corn | A.Reap_Grain => P.Corn,
               when A.Closing_Cut | A.Rest_Grass | A.Curing_Hay | A.Gather_Hay | A.Stubble => P.Meadow,
               when others => P.Uncoloured);
         X : constant Vec3 := A.Along (S.Way);
         Y : constant Vec3 := A.Across (S.Way);
         U : constant Float := A.Length_M (S) / 2.0 - 0.15;
         V : constant Float := A.Width_M / 2.0 - 0.15;
         procedure Peg (I, J, Sign : Float) is
            Foot : Vec3 := A.Point (S, I, J);
         begin
            Foot.Z := Castle.Nav.Surface_Z (Foot.X, Foot.Y);
            if abs (Foot.Z - S.Centre.Z) <= 1.5 then
               P.Put_Field_Peg ((X * Sign, Y * Sign, (0.0, 0.0, 1.0), Foot), Tag);
            end if;
         end Peg;
      begin
         Peg (-U, -V, 1.0);
         Peg (-U,  V, 1.0);
         Peg ( U, -V, -1.0);
         Peg ( U,  V, -1.0);
         if S.Cut.Green > 0 and then not S.Cut.Cleared then
            --  The cut lies loose across the slope. Each armful rests
            --  on its own patch of ground until a hand takes it away.
            declare
               Dry : constant Boolean := S.Cut.Dry_At > 0 and then Ticks / Tick_Hz + A.Drying_S / 3 >= S.Cut.Dry_At;
               Run : constant Positive := S.Bays * A.Metres_Per_Bay;
               Fullness : constant Float := Float (S.Cut.Green) / Float (S.Cut.Mown);
            begin
               for I in 0 .. S.Cut.Mown - 1 loop
                  if (I / Run) mod 3 = 0 and then
                    (I = 0 or else Float ((I * 13) mod 17 + 1) <= Fullness * 26.0)
                  then
                     declare
                        J : constant Natural := (I * 17 + I / Run) mod 13;
                        Twist : constant Float := Float (J - 6) * 0.033;
                        Q : Vec3 := A.Row_Centre (S, I)
                          + Y * (Float (3 - I / Run) * 0.20 + Twist * 0.55);
                        Height : constant Float := 0.32 + (0.22 + 0.054 * Float (J)) * Fullness;
                     begin
                        Q.Z := Castle.Nav.Surface_Z (Q.X, Q.Y);
                        if abs (Q.Z - S.Centre.Z) < 1.6 then
                           P.Put_Hay (((X + Y * Twist) * (if I mod 2 = 0 then 1.15 else -1.08),
                                       (Y - X * Twist) * (if I mod 2 = 0 then 1.0 else -1.0),
                                       (0.0, 0.0, Height), Q),
                                      (if Dry then P.Dry_Grass else P.Windrow), 1);
                        end if;
                     end;
                  end if;
               end loop;
            end;
         end if;
      end Mark;
   begin
      for Z in 1 .. Zone_Count loop
         declare
            V : constant Apiary_View := Apiary_At (Z);
            Range_2 : constant Float := (V.X - Cam.X) ** 2 + (V.Y - Cam.Y) ** 2;
            Flight : constant Float := Flame_T + 0.47 * Float (Z);
         begin
            if V.Ordered and then Range_2 <= 70.0 ** 2 then
               P.Put_Apiary (((Cos (V.Yaw), Sin (V.Yaw), 0.0), (-Sin (V.Yaw), Cos (V.Yaw), 0.0),
                               (0.0, 0.0, 1.0), (V.X, V.Y, V.Z)),
                              (if V.Built then 1.0 else V.Raising), V.Weaving,
                              V.Skeps, V.Occupied, V.Selected, V.Tilt,
                              V.Flying and then Range_2 <= 24.0 ** 2, Flight, Missing => V.Missing);
            end if;
            if V.Swarm and then (V.Branch.X - Cam.X) ** 2 + (V.Branch.Y - Cam.Y) ** 2 <= 40.0 ** 2 then
               P.Put_Swarm (V.Branch, Flight);
            end if;
         end;
         for N in A.Number loop
            declare
               S : constant A.Strip := Field_At (Z, N);
               D2 : constant Float := P.Field_Range_2 (S, (Cam.X, Cam.Y, 0.0));
            begin
               if A.Marked (S) and then D2 <= 100.0 ** 2 then
                  Mark (S, Field_Work (Z, N));
                  if D2 <= 32.0 ** 2 and then (for some B in 1 .. S.Bays => S.Dressed (B)) then
                     Dressing (S);
                  end if;
                  if S.Bed.Turned > 0 then
                     Shown := Shown + 1;
                     Plots (Shown) := (S, D2 <= 40.0 ** 2);
                  end if;
               end if;
            end;
         end loop;
      end loop;
      --  Five clumps share one figure. Leave most free slots to the crops.
      Scattered := Natural'Min (Scattered, (CF.Max_Figures - CF.Figure_Count) / 8 * 5);
      if Scattered > 0 then
         CF.Add_Rigid (P.Muck_Clump, Clumps (1 .. Scattered));
      end if;
      P.Put_Fields (Plots (1 .. Shown), Natural (Long_Float'Floor (Game_Clock / 24.0)), Soil_Height'Access);
   end Show_Fields;

   procedure Show_Yard_Fires is
      use Castle.Colony;
      package EQ renames Castle.Equipment;
      use type EQ.Action;
      function Setting_Down (Base : Vec3) return Boolean is
         function Serving (R : Cart_Report) return Boolean is
            W : EQ.Hand_Work;
         begin
            if R.Action /= Serve_Camp or else R.Handler = 0 then
               return False;
            end if;
            W := Kitchen_And_Kit (R.Handler);
            return W.Kind = EQ.Set_Crock and then Dot (W.Tray - Base, W.Tray - Base) < 0.0001;
         end Serving;
      begin
         return (for some K in 1 .. Cart_Count => Serving (Report_On_Cart (K)));
      end Setting_Down;
   begin
      for Z in 1 .. Zone_Count loop
         declare
            F : constant Yard_Fire_View := Yard_Fire (Z);
            function G (X, Y : Float) return Vec3 is
               H : constant Float := Castle.Nav.Surface_Z (X, Y);
            begin
               return (X, Y, (if H >= 0.0 then H else F.Spot.Z));
            end G;
         begin
            if F.Set and then not F.Built then
               if F.Stones > 0 then
                  Prop_Grid (Castle.Props.Stone, G (F.Spot.X - 0.3, F.Spot.Y), 4 * F.Stones, 2, 0.24, 0.15);
               end if;
               if F.Logs > 0 then
                  Log_Stack (G (F.Spot.X + 0.35, F.Spot.Y), Ada.Numerics.Pi / 2.0, F.Logs, 2);
               end if;
            elsif F.Set then
               for K in 0 .. 7 loop
                  declare
                     A : constant Float := (if Crock_Poses then F.Turn else 0.0)
                       + 2.0 * Ada.Numerics.Pi * Float (K) / 8.0;
                  begin
                     Castle.Props.Put (Castle.Props.Stone, G (F.Spot.X + Yard_Ring * Cos (A), F.Spot.Y + Yard_Ring * Sin (A)),
                                       A + Ada.Numerics.Pi / 2.0);
                  end;
               end loop;
               Castle.Props.Put ((if Yard_Alight (F) then Castle.Props.Embers else Castle.Props.Ashes),
                                 G (F.Spot.X, F.Spot.Y), 0.3 + Float (Z));
               if Crock_Poses and then F.Stew > 0 then
                  declare
                     A : constant Float := F.Turn + Ada.Numerics.Pi / 4.0;
                     Base : constant Vec3 := EQ.Crock_At_Fire (F.Spot, (Cos (A), Sin (A), 0.0));
                  begin
                     if not Setting_Down (Base) then
                        Castle.Props.Put (Castle.Props.Crock, Base, A + Ada.Numerics.Pi / 2.0);
                     end if;
                  end;
               end if;
               if Yard_Alight (F) then
                  Castle.Fire.Show (G (F.Spot.X, F.Spot.Y), Yard_Flame * F.Heat, Flame_T + 7.3 * Float (Z), Wind_Now,
                                    Dying => Yard_Dying (F));
               end if;
            end if;
         end;
      end loop;
   end Show_Yard_Fires;

   --  The zones: each one's ground filled in, a line round its edge (a
   --  stockpile's, the camp's); and the paths planned, as far as they are
   --  still to lay.
   procedure Show_Fishing is separate;

   procedure Show_Zones is
      use Castle.Colony;
      --  (in the zoning state the zones are what is looked at: each one's ground and edge drawn
      --  bolder than they were when they lay on the ground always; first values)
      function Bold (S : Castle.Zone_Marks.Style) return Castle.Zone_Marks.Style is
        (if not Castle.Actions.Designate then S
         else (Fill      => (S.Fill.R, S.Fill.G, S.Fill.B, Float'Min (0.45, S.Fill.A * 2.5)),
               Edge      => (S.Edge.R, S.Edge.G, S.Edge.B, 0.95),
               Edge_W    => 0.16,
               Of_Ground => S.Of_Ground));
   begin
      Castle.Zone_Marks.Show_Paths;
      for Z in 1 .. Zone_Count loop
         Castle.Zone_Marks.Show_Zone
           (Z, Bold ((if Castle.Actions.Designate and then Zone_At (Z).Leaving then Castle.Zone_Marks.Leaving
                      else (case Zone_At (Z).Kind is
                               when Stockpile_Zone  => Castle.Zone_Marks.Stockpile,
                               when Camp_Zone       => Castle.Zone_Marks.Camp,
                               when Habitation_Zone => Castle.Zone_Marks.Housing,
                               when Fisher_Zone     => Castle.Zone_Marks.Housing,
                               when Stable_Zone     => Castle.Zone_Marks.Stable))));
      end loop;
      Castle.Zone_Marks.Show_Houses;
      --  (a hovel marked to be taken down: its lot edged as a thing that is to go)
      if Castle.Actions.Designate then
         for H in 1 .. House_Count loop
            if House_At (H).Marked then
               Castle.Zone_Marks.Show_Lot (House_At (H).Drawn, House_At (H).Corner (1).Z + 0.05,
                                           Castle.Zone_Marks.Refused_C, 0.12);
            end if;
         end loop;
      end if;
   end Show_Zones;

   Shop_Gables : Boolean := True;

   procedure Show_Bench (H : Natural) is
      use Castle.Colony;
      use Castle.Construction;
      Logs : constant Natural := (if H = Bench_Site then Bench_Wood else 0);
      Outside : constant Boolean := Logs > 0 and then At_Shed;
      function Visible (N : Castle.Equipment.Rack_Count; Yard : Boolean) return Castle.Equipment.Rack_Count is
        (if N > 0 and then (for some I in 1 .. Members =>
            Serf_Of (I) > 0 and then Rack_Log (I).House = H and then Rack_Log (I).Outside = Yard
              and then not Rack_Log (I).Stowing and then Rack_Log (I).Slot = N)
         then N - 1 else N);
      use type Castle.Equipment.Shed_Stage;
      use type Castle.Equipment.Room_Stage;
      Up : constant Vec3 := (0.0, 0.0, 1.0);
   begin
      if Has_Bench (H) or else Logs > 0 then
         declare
            X : Vec3 := Bench_Across (H);
            Place : Vec3 := Bench_Place (H);
            Held : constant Boolean := Logs > 0 and then Castle.Serfs.Building_Tools and then Carpenter > 0
              and then Building_Work (Carpenter).Kind in Hollow_Bowl | Seat_Staves | Fit_Handle;
         begin
            --  Old houses turn their contents at draw time. New diagonal
            --  plans already give the bed and the bench in world space.
            if H > 0 and then House_Turns (H).People and then House_Turns (H).Radians /= 0.0 then
               declare
                  Yaw : Float := Arctan (X.Y, X.X);
               begin
                  Through_Turn (H, Place, Yaw);
                  X := (Cos (Yaw), Sin (Yaw), 0.0);
               end;
            end if;
            Castle.Props.Put_Bench ((X, Cross (Up, X), Up, Place), Has_Bench (H),
                                    (if Outside then 0 else Logs), Bench_Order, Held);
            if H > 0 and then Room_Of (H) >= Castle.Equipment.Screen_Log then
               declare
                  package WR renames Castle.Workrooms;
                  R : WR.Plan := Room_Plan (H);
                  Hand : constant Float := (if Dot (Cross (Up, R.X), R.Y) < 0.0 then -1.0 else 1.0);
                  Sight : constant Vec3 := Castle.Camera.Eye (Cam) - Place;
                  --  Keep the room legible from above. Low down, clear
                  --  only the nearest panel facing out from the bench.
                  Low : constant Boolean := Cam.Pitch < 0.92 and then
                    Castle.Cutaway.Cover_At (Place.X, Place.Y, Place.Z + 1.0) < 0.5;
                  To_Front : constant Float := WR.Front - Dot (Sight, X);
                  To_Screen : constant Float := Hand * Dot (Sight, Cross (Up, X)) - WR.Screen;
               begin
                  R.Origin := Place;
                  R.X := X;
                  R.Y := Cross (Up, X) * Hand;
                  Castle.Props.Put_Workroom
                    (R, Room_Of (H), Visible (Rack_Logs (H), False),
                     Cut_Screen => Low and then To_Screen > Float'Max (0.0, To_Front),
                     Cut_Return => Low and then To_Front > 0.0 and then To_Front >= To_Screen);
               end;
            end if;
            if H > 0 and then Castle.Workrooms."/=" (Store_Of (H).Stage, Castle.Workrooms.Planned) then
               declare
                  P : constant Castle.Workrooms.Store_Plan := Store_Plan (H);
                  S : Castle.Workrooms.Timber_Store := Store_Of (H);
               begin
                  S.Logs := Visible (S.Logs, True);
                  Castle.Props.Put_Timber_Store
                    (P, S, Cutaway => Castle.Cutaway.Piece_Cover (H, P.Root - P.Along, P.Root + P.Along) < 0.5);
               end;
            end if;
            if H > 0 and then Shed_Of (H) /= Castle.Equipment.Bare then
               Place := Shed_Place (H);
               if House_Turns (H).People and then House_Turns (H).Radians /= 0.0 then
                  declare
                     Yaw : Float := 0.0;
                  begin
                     Through_Turn (H, Place, Yaw);
                  end;
               end if;
               declare
                  Along : constant Vec3 := Cross (X, Up);
               begin
                  Castle.Props.Put_Shed
                    ((Along, X, Up, Place), Shed_Of (H), (if Outside then Logs else 0),
                     (if Table_Delivery.Source = H then Table_Delivery.Kind
                      elsif H = Bench_Site and then At_Shed then Bench_Order else Castle.Equipment.No_Project), Held,
                     Cutaway => Castle.Cutaway.Piece_Cover (H, Place - Along, Place + Along) < 0.5,
                     Room => Room_Of (H),
                     Eave => (if Shop_Gables and then Castle.Mesher.Full_Thatch then Shed_Eave (H) else 0.0),
                     Boards => (if H = Bench_Site and then Bench_Order in Castle.Equipment.Furniture
                                then 0 else Table_Wood (H)));
               end;
            end if;
         end;
      end if;
   end Show_Bench;

   --  What lies in the stockpiles, each place's lying the way its lot
   --  does: baskets (one to a gatherer's load, four at most), logs and
   --  sheaves stacked, stones, clods of earth, covered meat tubs, hides laid flat.
   --  On the storehouse's floor the baskets stand in tiers, four to a tier
   --  (a place's own worth each: Castle.Colony.Floor_Stack of them), and a
   --  barrel's place may have a second barrel on the first, which is then shut.
   procedure Show_Rods (Base : Castle.Poses.Frame; Site : Vec3) is
      package F renames Castle.Colony.Fishing;
      package A renames Castle.Angling;
      Sill : constant Castle.Poses.Frame := Castle.Angling_Geometry.On_Sill (Base, F.Behind (Site));
   begin
      for Which in A.Slot loop
         declare
            V : constant F.Rod_View := F.Rod (Which);
         begin
            if not A.In_Hand (V.State.Doing, V.Progress) then
               Castle.Fishing_Tackle.Put_Stored
                 ((if V.State.Doing in A.Dropped .. A.Picking_Up then V.Base else Sill), Which);
               if V.Lake_Fish > 0 and then V.State.Doing in A.Dropped .. A.Picking_Up then
                  Castle.Hut_Fittings.Put_Loose (V.State.Loose, V.Lake_Fish);
               end if;
            end if;
         end;
      end loop;
   end Show_Rods;

   procedure Show_Rack_Cargo (Buckets : Natural) is
      use Castle.Colony, Castle.Caravan;
      package RD renames Castle.Rack_Delivery;
      use type RD.Stage;
      V : constant Rack_View := Rack_Work;
      R : RD.Shipment renames V.Shipment;
      K : constant Rack_Load := R.Next;
      S : constant Natural := (if R.Hand > 0 then Serf_Of (R.Hand) else 0);
      function In_Hand return Boolean is
        (S > 0 and then V.Action in Lifting_Load .. Lowering
         and then (K not in RD.Pails or else V.Action /= Lifting_Load or else V.Progress >= 0.55));
      procedure Stack (Site : RD.Site; Piece : Rack_Load) is
      begin
         Castle.Props.Put_Rack_Load (RD.Set_Down (Site, Piece), Heading_Of (Site.X, 0.0), Piece);
      end Stack;
   begin
      if not RD.Pending (R) then
         return;
      end if;
      --  Pin the halves together on the ground, then tip the whole
      --  frame up about the foot. The move to the store reverses this.
      if R.Phase = RD.Folding or else (V.Action = Assembling and then V.Progress >= 0.5) then
         declare
            Folding : constant Boolean := R.Phase = RD.Folding;
            Site : constant RD.Site := (if Folding then R.Origin else R.Target);
            T : constant Float := Rack_Fold (V);
            Frame : constant Castle.Poses.Frame := Rack_Frame (V);
            Stock : constant Castle.Equipment.Counts :=
              (if Folding and then T = 0.0 then Kit_On_Rack else [others => 0]);
         begin
            if not Folding or else T <= 0.5 then
               Castle.Props.Put_Tool_Rack (Frame, Stock);
               Show_Rods (Frame, Site.Base);
            else
               for Piece in RD.Timber loop
                  Castle.Props.Put_Rack_Load (RD.Folded_At (Site, Piece), V.Turn, Piece, R.Items (Piece));
               end loop;
            end if;
            if Folding and then T > 0.0 then
               for Piece in Rack_Load loop
                  if Piece not in RD.Timber and then R.Items (Piece) > 0 then
                     Castle.Props.Put_Rack_Load (RD.Folded_At (Site, Piece), V.Turn, Piece, R.Items (Piece));
                  end if;
               end loop;
            end if;
         end;
      end if;
      if not RD.Standing (R) and then R.Phase /= RD.Folding then
         for J in 1 .. Natural'Min (Buckets, 4) loop
            declare
               Pail : constant RD.Pails := Rack_Load'Val (J - 1);
            begin
               Castle.Props.Put_Rack_Load (RD.Pail_At (R.Target, Pail), Heading_Of (R.Target.X, 0.0), Pail);
            end;
         end loop;
         for Piece in RD.Timber loop
            exit when V.Action = Assembling and then V.Progress >= 0.5;
            if Piece < K or else (Piece = K and then V.Action = Assembling) then
               Stack (R.Target, Piece);
            end if;
         end loop;
      end if;
      if R.Phase = RD.Moving then
         --  Folded boards are separate from the tied inventory at
         --  the old counter. Leave every unclaimed load in sight.
         for Piece in Rack_Load loop
            if RD.At_Source (R, Piece) and then
              (Piece /= K or else (not In_Hand and then V.Action in Waiting .. Lifting_Load))
            then
               Castle.Props.Put_Rack_Load (RD.Folded_At (R.Origin, Piece), Heading_Of (R.Origin.X, 0.0), Piece, R.Items (Piece));
            end if;
         end loop;
      end if;
      if In_Hand and then K not in RD.Pails then
         if V.Action = Bearing then
            Castle.Props.Put_Rack_Load (Castle.Serfs.Log_Rest (S, Rack_Half_Width (K), 0.50),
                                        Castle.Serfs.Heading (S), K, R.Items (K));
         else
            declare
               F : constant Castle.Poses.Frame := Castle.Serfs.Rail_Load (S);
            begin
               Castle.Props.Put_Rack_Load (F.O, Heading_Of (F.X, V.Turn), K, R.Items (K));
            end;
         end if;
      elsif R.Loose.Z > 0.0 and then not In_Hand then
         Castle.Props.Put_Rack_Load (V.Place, V.Turn, K, R.Items (K));
      end if;
   end Show_Rack_Cargo;

   procedure Show_Stockpiles is
      use Castle.Colony;
      package EQ renames Castle.Equipment;
      use type EQ.Ingredient;
      type Visit is record
         Worker : Positive;
         Work : EQ.Hand_Work;
      end record;
      Cooks : array (1 .. Max_Members) of Visit;
      Reaching : Natural := 0;

      procedure Show_Tub (C : Cell_View; X, Y : Vec3) is
         use type EQ.Action;
         Opening, Unhook : Float := 0.0;
         Serving : Natural := 0;
         On_Rail : Boolean := C.Fresh_Lb > 0;
      begin
         for I in 1 .. Reaching loop
            declare
               W : EQ.Hand_Work renames Cooks (I).Work;
            begin
               if W.Target = C.Centre + (0.0, 0.0, EQ.Rail_Grip_M) then
                  On_Rail := True;
                  Unhook := (if W.Kind = EQ.Lift_Food then Castle.Noise.Smoothstep (0.72, 1.0, W.Progress) else 1.0);
               elsif W.Target = C.Centre + (0.0, 0.0, EQ.Tub_Grip_M) then
                  if W.Kind = EQ.Lift_Food then
                     Opening := Float'Max (Opening, Castle.Noise.Smoothstep (0.15, 0.60, W.Progress));
                     Serving := Cooks (I).Worker;
                  else
                     Opening := Float'Max (Opening, 1.0 - Castle.Noise.Smoothstep (0.62, 1.0, W.Progress));
                  end if;
               end if;
            end;
         end loop;
         if C.Count > 0 or else Opening > 0.0 or else On_Rail then
            Castle.Props.Put_Tub ((X, Y, (0.0, 0.0, 1.0), C.Centre), Opening);
            if On_Rail then
               declare
                  To_Fire : constant Vec3 := Camp - C.Centre;
                  Along : constant Vec3 := (if abs Dot (To_Fire, X) > abs Dot (To_Fire, Y) then Y else X);
                  Vertical : constant Vec3 := (0.0, 0.0, 1.0);
               begin
                  Castle.Props.Put_Meat_Rail
                    ((Along, Cross (Vertical, Along), Vertical, C.Centre), C.Fresh_Lb, Unhook);
               end;
            end if;
            if Serving > 0 then
               --  The cut lies across the palms before they close on it.
               Castle.Props.Put (Castle.Props.Joint, C.Centre + (0.0, 0.0, EQ.Tub_Board_M),
                                 Castle.Serfs.Heading (Serving) - Ada.Numerics.Pi / 2.0);
            end if;
         end if;
      end Show_Tub;

      --  A catch the angler has let go of over this place, from the string
      --  (Castle.Serfs.Give_Catch) down to where the count will have it.
      procedure Show_Falling (C : Cell_View) is
         package FT renames Castle.Fishing_Tackle;
         package S renames Castle.Serfs;
         use type Castle.Angling.Step;
      begin
         for Pole in FT.Slot loop
            declare
               V : constant Fishing.Rod_View := Fishing.Rod (Pole);
               I : constant Natural := V.State.Hand;
            begin
               if V.State.Doing = Castle.Angling.Delivering and then V.Catch and then I in 1 .. Members
                 and then Serf_Of (I) > 0 and then Doing (I) = Putting_Down and then V.Progress >= S.Catch_Transfer
                 and then V.Target.X = C.Centre.X and then V.Target.Y = C.Centre.Y
               then
                  Castle.Fish_Stock.Fall
                    ([for K in FT.Slot => FT.On_String (V.Target, S.Heading (Serf_Of (I)), K)],
                     C.Centre, C.Turn, C.Count, (V.Progress - S.Catch_Transfer) / (1.0 - S.Catch_Transfer));
               end if;
            end;
         end loop;
      end Show_Falling;

      Spot : constant array (1 .. 4) of Vec3 :=
        [(-0.2, -0.2, 0.0), (0.2, 0.2, 0.0), (0.2, -0.2, 0.0), (-0.2, 0.2, 0.0)];
   begin
      for K in 1 .. Fishing.Fallen loop
         declare
            Catch : constant Fishing.Fallen_Catch := Fishing.On_Ground (K);
         begin
            Castle.Hut_Fittings.Put_Loose (Catch.Place, Catch.Count);
         end;
      end loop;
      if Has_Stake and then Placed and then Members > 0 then
         declare
            use type EQ.Action;
            use type EQ.Tool;
            Stock : EQ.Counts := Rack_Stock;
            Bows_In_Service : Natural := 0;
            X : constant Vec3 := Rack_Across;
            Up : constant Vec3 := (0.0, 0.0, 1.0);
            Y : constant Vec3 := Cross (Up, X);
         begin
            for I in 1 .. Members loop
               declare
                  W : constant EQ.Hand_Work := Kitchen_And_Kit (I);
               begin
                  if Serf_Of (I) > 0 and then W.Food = EQ.Red_Meat and then
                    (W.Kind = EQ.Lift_Food or else (W.Kind = EQ.Carry_Food and then W.Progress < 1.0))
                  then
                     Reaching := Reaching + 1;
                     Cooks (Reaching) := (Serf_Of (I), W);
                  end if;
                  if Castle.Hand_Tools.Lifting (W) then
                     Stock (W.Which) := Stock (W.Which) - 1;
                     if W.Kind = EQ.Service_Tool and then W.Which = EQ.Bow then
                        Bows_In_Service := Bows_In_Service + 1;
                     end if;
                  end if;
               end;
            end loop;
            if Castle.Rack_Delivery.Standing (Rack_Work.Shipment) then
               Castle.Props.Put_Tool_Rack ((X, Y, Up, Kit_Rack), Stock, Bows_In_Service);
               Show_Rods ((X, Y, Up, Kit_Rack), Kit_Rack);
            end if;
            Show_Rack_Cargo (Stock (EQ.Bucket));
            if Storehouse in 1 .. House_Count and then House_At (Storehouse).Phase = Standing then
               Show_Bench (0);
            end if;

         end;
      end if;
      for K in 1 .. Cell_Count loop
         declare
            C  : constant Cell_View := Cell_At (K);
            Ct : constant Float := Cos (C.Turn);
            St : constant Float := Sin (C.Turn);
            --  a shelf's: its way into the room from its wall, and along it
            Off  : constant Float := Sqrt ((C.Centre.X - C.Wall.X) ** 2 + (C.Centre.Y - C.Wall.Y) ** 2);
            Into : constant Vec3 :=
              (if Off > 0.01 then ((C.Centre.X - C.Wall.X) / Off, (C.Centre.Y - C.Wall.Y) / Off, 0.0)
               else (1.0, 0.0, 0.0));
            Shelf_Turn : constant Float := Arctan (Into.Y, Into.X) - Ada.Numerics.Pi / 2.0;
         begin
            if C.Fit in Meat_Barrel | Water_Barrel then
               if C.Made then
                  Castle.Props.Put (Castle.Props.Barrel (Water => C.Fit = Water_Barrel and then C.Count > 0
                                                                  and then not C.Second),
                                    C.Centre, C.Turn + 0.3 * Float (K mod 5));
                  if C.Second then            --  (open and full of water only once the lower one's worth is in)
                     Castle.Props.Put (Castle.Props.Barrel (Water => C.Fit = Water_Barrel and then C.Count > Barrel_Pails),
                                       C.Centre + (0.0, 0.0, Castle.Props.Barrel_Tall),
                                       C.Turn + 0.3 * Float (K mod 5) + 0.9);
                  end if;
               end if;
            elsif C.Fit = Shelf then
               if C.Made then
                  Castle.Props.Put (Castle.Props.Shelf, (C.Wall.X, C.Wall.Y, C.Centre.Z), Shelf_Turn);
                  for J in 1 .. Natural'Min (Shelf_Hides, (if C.Kind = Hide then C.Count else 0)) loop
                     declare
                        Board : constant Positive := (J - 1) / 2 + 1;
                        Along : constant Float := (if J mod 2 = 1 then -0.24 else 0.24);
                     begin
                        Castle.Props.Put (Castle.Props.Hide,
                                          (C.Wall.X, C.Wall.Y, C.Centre.Z) + Into * 0.2
                                          + (-Into.Y * Along, Into.X * Along, Castle.Props.Shelf_Boards (Board)),
                                          Shelf_Turn);
                     end;
                  end loop;
               end if;
            elsif C.Fit = Lean then
               if C.Count > 0 and then C.Kind = Ladder then      --  leaned against the storehouse's wall
                  Castle.Props.Put_Ladder (C.Centre, (C.Wall.X, C.Wall.Y, C.Centre.Z + 2.0));
               end if;
            elsif C.Kind = Fish then
               Castle.Fish_Stock.Put (C.Centre, C.Turn, C.Count);
               Show_Falling (C);
            elsif C.Count > 0 and then C.Kind in Hive_Goods then
               --  The cook lifts the last jar from the top tier.
               declare
                  L : constant Castle.Figures.Look_Id :=
                    (if C.Kind = Honey then Castle.Props.Honey_Jar else Castle.Props.Wax_Cakes);
               begin
                  Castle.Props.Put_Hive_Boards (((Ct, St, 0.0), (-St, Ct, 0.0), (0.0, 0.0, 1.0), C.Centre));
                  for J in 1 .. C.Count loop
                     Castle.Props.Put (L, C.Centre + Castle.Piles.Hive_Offset (J, C.Turn, C.Kind = Honey), C.Turn);
                  end loop;
               end;
            elsif C.Count > 0 and then C.Kind in Berries | Vegetables | Apples | Grain then
               --  (a tier to a place's own worth of it: the first as it always was, four baskets at the most)
               for Tier in 0 .. (C.Count - 1) / Cell_Limit (C.Kind) loop
                  declare
                     In_Tier : constant Natural := Natural'Min (Cell_Limit (C.Kind), C.Count - Tier * Cell_Limit (C.Kind));
                  begin
                     for J in 1 .. Natural'Min (4, (In_Tier + Carry_Limit (C.Kind) - 1) / Carry_Limit (C.Kind)) loop
                        Castle.Props.Put (Castle.Props.Basket_Of (case C.Kind is
                                                                     when Vegetables => Castle.Props.Vegetable_Heap,
                                                                     when Apples => Castle.Props.Apple_Heap,
                                                                     when Grain => Castle.Props.Grain_Heap,
                                                                     when others => Castle.Props.Berry_Heap),
                                          C.Centre + (Spot (J).X * Ct - Spot (J).Y * St, Spot (J).X * St + Spot (J).Y * Ct,
                                                      Float (Tier) * Castle.Props.Basket_Tall),
                                          0.4 * Float (J + K) + 0.7 * Float (Tier));
                     end loop;
                  end;
               end loop;
            elsif C.Count > 0 and then C.Kind in Wood | Straw | Stone then
               declare
                  package P renames Castle.Piles;
                  B : constant Stack_Bed := Stack_At (K);
                  Worker : Natural := 0;
               begin
                  if C.Kind in Wood | Straw then
                     for I in 1 .. Members loop
                        if Serf_Of (I) > 0 and then Pile_Load (I).Place = K then
                           Worker := I;
                           exit;
                        end if;
                     end loop;
                  end if;
                  if Worker > 0 and then C.Kind = Straw then
                     Still_Tied (B, Open_Ties (B, Pile_Load (Worker)));
                  else
                     P.Put (B, (if C.Kind = Wood then P.Logs elsif C.Kind = Straw then P.Sheaves else P.Stones),
                            C.Count - Boolean'Pos (Worker > 0 and then not Pile_Load (Worker).Stowing),
                            (if C.Kind = Straw then Carry_Limit (Straw) else 1));
                  end if;
               end;
            elsif C.Count > 0 and then C.Kind = Earth then
               Prop_Grid (Castle.Props.Clod, C.Centre, (C.Count + 3) / 4, 3, 0.27, 0.2, C.Turn);
            elsif C.Kind = Meat or else (Reaching > 0 and then C.Kind = Nothing) then
               --  On the last cut the cell empties before the hands have risen.
               Show_Tub (C, (Ct, St, 0.0), (-St, Ct, 0.0));
            elsif C.Count > 0 and then C.Kind = Hide then
               Prop_Grid (Castle.Props.Hide, C.Centre, C.Count, 1, 0.0, 0.05, C.Turn);
            elsif C.Count > 0 and then C.Kind = Ladder then         --  stood in its place, propped on a pole
               for J in 1 .. C.Count loop
                  Castle.Props.Put_Ladder_Stood (C.Centre, C.Turn, J);
               end loop;
            elsif C.Count > 0 and then C.Kind = Hay then
               Castle.Props.Put_Hay (((Ct, St, 0.0), (-St, Ct, 0.0), (0.0, 0.0, 1.0), C.Centre),
                                     (if C.Fit in Ground | Staging then Castle.Props.Under_Cap
                                      else Castle.Props.In_Store), C.Count);
            elsif C.Count > 0 and then C.Kind in Sowing_Seed and then C.Fit in Ground | Staging | Crib then
               Castle.Props.Put_Seed_Sacks
                 (((Ct, St, 0.0), (-St, Ct, 0.0), (0.0, 0.0, 1.0), C.Centre),
                  Pack_For (C.Kind), C.Count, Carry_Limit (C.Kind), C.For_Sowing);
            elsif C.Count > 0 and then C.Kind in Salt | Cart_Provision then
               declare
                  Load : constant Positive := Carry_Limit (C.Kind);
               begin
                  Prop_Grid (Castle.Props.Sack (Pack_For (C.Kind)), C.Centre,
                             (C.Count + Load - 1) / Load, 2, 0.42, 0.24, C.Turn);
               end;
            elsif C.Count > 0 and then Castle.Goods.Stood_In (C.Kind) then     --  no model of its own: a stand-in to a load
               declare
                  Load  : constant Positive := Natural'Max (1, Carry_Limit (C.Kind));
                  Loads : constant Positive := (C.Count + Load - 1) / Load;
               begin
                  case Castle.Goods.Shown_As (C.Kind) is
                     when Castle.Goods.Barrel =>        --  (stood two side by side, two high at the most)
                        Prop_Stack (Stand_In_Look (C.Kind), C.Centre, C.Turn, Loads, 2, 0.58, Castle.Props.Barrel_Tall,
                                    Rows => 2, Straight => True);
                     when Castle.Goods.Crate =>         --  (stacked squarely, two side by side, three high at the most)
                        Prop_Stack (Stand_In_Look (C.Kind), C.Centre, C.Turn, Loads, 2, 0.44, Castle.Props.Crate_Tall,
                                    Rows => 3, Straight => True);
                     when Castle.Goods.Sack | Castle.Goods.No_Stand_In =>
                        Prop_Grid (Stand_In_Look (C.Kind), C.Centre, Loads, 2, 0.42, 0.24, C.Turn);
                  end case;
               end;
            end if;
         end;
      end loop;
      --  logs where trees came down
      for K in 1 .. Pile_Count loop
         declare
            P : constant Pile_View := Pile_At (K);
         begin
            if P.Count > 0 then
               Log_Stack (P.Centre, P.Turn, P.Count, 3);
            end if;
         end;
      end loop;
      --  deer brought down: lying where they fell, or across a hunter's shoulders
      for K in 1 .. Carcass_Count loop
         if Carcass_Used (K) then
            declare
               C : constant Carcass_View := Carcass_At (K);
            begin
               if C.Lying then
                  Lying_Deer (C.Centre, C.Turn, C.Class);
               elsif C.Holder in 1 .. Members and then Serf_Of (C.Holder) > 0 then
                  Carried_Deer (Serf_Of (C.Holder), C.Class);
               end if;
            end;
         end if;
      end loop;
      for K in 1 .. Arrow_Count loop
         Show_Arrow (Arrow_At (K));
      end loop;
      declare
         Parked : constant Castle.Construction.Scaffold := Stored_Scaffold;
      begin
         if Parked.Rungs > 0 then
            Castle.Props.Show_Scaffold (Castle.Construction.Folded_Scaffold (Parked.Base, Parked.Forward, 0.0), 0.0);
         end if;
      end;
      for I in 1 .. Members loop
         if Carrying_Scaffold (I) and then Serf_Of (I) > 0 then
            Castle.Props.Show_Scaffold (Castle.Serfs.Scaffold_In_Hand (Serf_Of (I)), 0.0);
         elsif Scaffold_Of (I).Rungs > 0 then
            Castle.Props.Show_Scaffold (Scaffold_Of (I), Scaffold_Opening (I), Scaffold_Wing (I));
         end if;
      end loop;
      --  a ladder against the eave of each house that has one standing at it
      for H in 1 .. House_Count loop
         declare
            L : constant Ladder_View := Ladder_At (H);
         begin
            --  The moving rails are drawn once, in the builder's hands.
            if L.Standing and then (for all I in 1 .. Members => Handling_At (I) /= H or else Serf_Of (I) = 0) then
               declare
                  Seat : constant Castle.Props.Ladder_Seat := Eave_Seat (H, L);
                  Foot : Vec3 := L.Foot;
                  Top  : Vec3 := Seat.Top;
                  Yaw  : Float := 0.0;
               begin
                  Through_Turn (H, Foot, Yaw);
                  Through_Turn (H, Top, Yaw);
                  Castle.Props.Put_Ladder (Foot, Top, Staged => True, Brace => Seat.Brace);
               end;
            end if;
         end;
      end loop;
      --  a bowl in the off hand, of stew from the pot or of raw food from the stores (Castle.Serfs.Bowls)
      if Castle.Serfs.Bowls then
         for I in 1 .. Members loop
            if Serf_Of (I) > 0 and then In_Palm (I) then
               Castle.Props.Put ((if Carrying (I) = Honey then Castle.Props.Honey_Jar else Castle.Props.Wax_Cakes),
                                 Castle.Serfs.Bowl_Rest (Serf_Of (I)), Castle.Serfs.Heading (Serf_Of (I)));
            elsif Serf_Of (I) > 0 and then Bowl_Of (I) /= No_Bowl then
               Castle.Props.Put (Castle.Props.Bowl (Stew => Bowl_Of (I) = Stew), Castle.Serfs.Bowl_Rest (Serf_Of (I)),
                                 Castle.Serfs.Heading (Serf_Of (I)));
            end if;
         end loop;
      end if;
      --  Shoulder loads. The stone tray follows the hands in Serfs.Submit.
      for I in 1 .. Members loop
         if Serf_Of (I) > 0 and then (Rack_Log (I).House > 0 or else Pile_Load (I).Kind /= Nothing) then
            Castle.Props.Put_In ((if Pile_Load (I).Kind = Straw then Castle.Props.Sheaf else Castle.Props.Log),
                                 Castle.Serfs.Rail_Load (Serf_Of (I)));
         elsif Serf_Of (I) > 0 and then Rail (I).Kind in Cart_Provision then
            Castle.Props.Put_In (Castle.Props.Sack (Pack_For (Rail (I).Kind)), Castle.Serfs.Rail_Load (Serf_Of (I)));
         elsif Serf_Of (I) > 0 and then Rail (I).Kind in Wood | Straw then
            Castle.Props.Put_In ((if Rail (I).Kind = Wood then Castle.Props.Log else Castle.Props.Sheaf),
                                 Castle.Serfs.Rail_Load (Serf_Of (I)));
         elsif Serf_Of (I) > 0 and then (Handling_At (I) > 0 or else (Ladder_Handling and then Carrying (I) = Ladder)) then
            Castle.Props.Put_In (Castle.Props.Ladder, Castle.Serfs.Ladder_Frame (Serf_Of (I)));
         elsif Serf_Of (I) > 0 and then not Fitting_Hive (I)
           and then (Carrying (I) /= Wood or else Kitchen_And_Kit (I).Kind not in Castle.Equipment.Bank_Hearth)
           and then Carrying (I) in Wood | Straw | Hay | Salt | Ladder | Cart_Provision
           and then (Carrying (I) not in Sowing_Seed or else Kitchen_And_Kit (I).Kind not in Castle.Equipment.Seed_Work)
           and then not Castle.Serfs.Fitting_Rungs (Serf_Of (I))
           and then (Carrying (I) /= Straw
                     or else (Making (I).Work.Resident = 0 and then Bedding_Phase (I) < 0.0 and then
                                Castle.Equipment."/=" (Kitchen_And_Kit (I).Kind, Castle.Equipment.Reap_Straw)))
         then
            Shoulder_Load (Serf_Of (I), (case Carrying (I) is
                                            when Wood => Log, when Salt | Cart_Provision => Sack, when Ladder => Ladder,
                                            when others => Sheaf), Hand_Share (Carried (I)), Pack_For (Carrying (I)));
         elsif Serf_Of (I) > 0 and then Castle.Goods.Stood_In (Carrying (I)) then
            --  (a kind with no model of its own: its stand-in on the shoulder, out from the head by its half width)
            Castle.Props.Put (Stand_In_Look (Carrying (I)),
                              Castle.Serfs.Log_Rest (Serf_Of (I),
                                                     (case Castle.Goods.Shown_As (Carrying (I)) is
                                                         when Castle.Goods.Barrel => 0.275,
                                                         when Castle.Goods.Crate  => 0.20,
                                                         when others              => 0.175)),
                              Castle.Serfs.Heading (Serf_Of (I)));
         end if;
      end loop;
   end Show_Stockpiles;

   --  The lord's cart: its body and four wheels round the bed that stands
   --  in the world, and the sacks of salt left in it (one to forty pounds,
   --  six at the most, the last ones on top).
   --  Its wheels turn as it is pulled (John, 2026-11-17: "Add cart wheel
   --  animations"): by as far as it has gone along its shafts since the
   --  frame before, over a wheel's radius.  Drawn only.  --no-wheel-roll:
   --  they slide, as they did.
   --  (and the kit cart, the arrival's: each cart its own)
   --  A cart drawn by a horse (the arrival, John, 2026-11-25: "horses pulling carts, and serfs leading
   --  horses pulling carts") has its shafts from its front end to the horse's sides, where the band
   --  round its barrel holds them (Castle.Animals.Band_Point), and its leader's lead from its hand to
   --  the horse's halter.  Drawing only.
   Wheels_Roll : Boolean := True;
   Cart_Roll   : array (1 .. Castle.Colony.Max_Carts) of Float := [others => 0.0];
   Cart_Was    : array (1 .. Castle.Colony.Max_Carts) of Vec3 := [others => (0.0, 0.0, 0.0)];
   Cart_Seen   : array (1 .. Castle.Colony.Max_Carts) of Boolean := [others => False];
   --  The straw in the stable's manger: sheaves laid on its top, two to a sheaf drawn, six at most.
   --  The trough drawn as a feeding trough (John, 2026-11-27: "We need to fix the bowl that they eat
   --  from, make it a bit larger and shaped better"; read as the horses' trough, the reading he was
   --  told): boards round the crate of plank blocks where it stands (Castle.Props.Trough), from the
   --  view's way out from its wall, its length and its depth, and the straw laid in it along its
   --  length, two abreast, two to a sheaf drawn, six at most.  Drawing only.
   --  --no-trough-boards: the crate bare with its sheaves stacked on its top, as before.
   Trough_Boards : Boolean := True;
   procedure Show_Manger (M : Castle.Colony.Manger_View) is
   begin
      if M.Here and then Trough_Boards then
         declare
            Out_V : constant Vec3 := (Cos (M.Out_Turn), Sin (M.Out_Turn), 0.0);
            Along : constant Vec3 := (Out_V.Y, -Out_V.X, 0.0);
            Wide  : constant Float := M.Deep / Castle.Props.Trough_Bed_Deep_M;
            N     : constant Natural := Natural'Min (6, (M.Sheaves + 1) / 2);
         begin
            Castle.Props.Put_In (Castle.Props.Trough,
                                 (X => Along * (M.Long / Castle.Props.Trough_Bed_Long_M), Y => Out_V * Wide,
                                  Z => (0.0, 0.0, 1.0), O => M.Top));
            for J in 0 .. N - 1 loop      --  (a row of two on the bed, a row on those; a last odd one in the middle)
               Castle.Props.Put
                 (Castle.Props.Sheaf,
                  M.Top + Out_V * (Wide * (Castle.Props.Trough_In_Y
                                            + (if J = N - 1 and then J mod 2 = 0 then 0.0
                                               else Castle.Props.Trough_In_M * (Float (J mod 2) - 0.5) / 2.0)))
                    + Along * (0.01 * Float ((J * 3) mod 5 - 2)) + (0.0, 0.0, 0.02 + 0.24 * Float (J / 2)),
                  M.Out_Turn - Ada.Numerics.Pi / 2.0 + 0.02 * Float ((J * 7) mod 5 - 2));
            end loop;
         end;
      elsif M.Here and then M.Sheaves > 0 then
         Prop_Stack (Castle.Props.Sheaf, M.Top, M.Turn, Natural'Min (6, (M.Sheaves + 1) / 2), 3, 0.27, 0.23, Rows => 2);
      end if;
      if M.Here and then M.Staged > 0 then
         Prop_Stack (Castle.Props.Sheaf, M.Stage_At, M.Turn, (M.Staged + 1) / 2, 3, 0.27, 0.23, Rows => 3);
      end if;
   end Show_Manger;

   procedure Show_Compost (Z : Positive) is
      C : constant Castle.Colony.Compost_View := Castle.Colony.Compost_At (Z);
      Loads : constant Natural := C.Fresh + C.Ripe;
      Up : constant Vec3 := (0.0, 0.0, 1.0);

      --  The rail can cross a step. Sink the skirt to the lower tread
      --  under this heap's footprint, keeping its crown at the same level.
      function Drop (Half_X, Half_Y : Float) return Float is
         X0 : constant Integer := Integer (Float'Floor (C.Centre.X * 4.0));
         Y0 : constant Integer := Integer (Float'Floor (C.Centre.Y * 4.0));
         Row : constant Integer := Integer (C.Centre.Z * 4.0) - 1;
         Margin : constant Float := 0.125 * (abs C.Along.X + abs C.Along.Y);
      begin
         for X in X0 - 4 .. X0 + 4 loop
            for Y in Y0 - 4 .. Y0 + 4 loop
               declare
                  D : constant Vec3 := ((Float (X) + 0.5) * 0.25 - C.Centre.X,
                                        (Float (Y) + 0.5) * 0.25 - C.Centre.Y, 0.0);
               begin
                  if abs Dot (C.Along, D) < Half_X + Margin and then abs Dot (C.Across, D) < Half_Y + Margin
                    and then Class_Of (Material_At (X, Y, Row)) /= Solid
                    and then Class_Of (Material_At (X, Y, Row - 1)) = Solid
                  then
                     return 0.25;
                  end if;
               end;
            end loop;
         end loop;
         return 0.0;
      end Drop;
   begin
      if Loads > 0 then
         declare
            --  Half extents and full height of the four Muck_Heap looks.
            Size : constant Vec3 := Heap_Size (Loads);
            Down : constant Float := Drop (Size.X, Size.Y);
         begin
            Castle.Props.Put_In (Castle.Props.Muck_Heap (Loads),
                                 (C.Along, C.Across, Up * (1.0 + Down / Size.Z), C.Centre - Up * Down));
         end;
      end if;
      if C.Dropped then
         Castle.Props.Put_In (Castle.Props.Muck_Clump, (C.Along, C.Across, Up, C.Loose));
      end if;
      for Bay in C.Sweepings'Range loop
         if C.Sweepings (Bay).Day > 0 and then
           (for all I in 1 .. Castle.Colony.Members =>
              (declare
                  W : constant Castle.Colony.Cleanout_View := Castle.Colony.Cleanout_At (I);
               begin
                  W.Yard /= Z or else W.Bay /= Bay or else W.Phase < Castle.Serfs.Muck_Taken))
         then
            Castle.Props.Put_In (Castle.Props.Muck_Clump, (C.Along, C.Across, Up, C.Sweepings (Bay).Point));
         end if;
      end loop;
   end Show_Compost;

   --  (the horse that drew each cart in, while it is led out of the shafts: until it is clear of
   --  them the shafts are drawn let down to the ground, with no bar across them, so that the bar
   --  is not drawn through the horse)
   Drawn_By    : array (1 .. Castle.Colony.Max_Carts) of Natural := [others => 0];

   procedure Show_Cart is
      package CP renames Castle.Props;
      use type Castle.Colony.Cart_Task;
      use type CP.Cart_Freight;
      use type CP.Crock_State;

      function On_Cart (R : Castle.Colony.Cart_Report) return CP.Crock_State is
         package EQ renames Castle.Equipment;
         use Castle.Colony;
      begin
         if R.Handler > 0 and then R.Action in Bring_Crock | Take_Crock
           and then Kitchen_And_Kit (R.Handler).Kind in EQ.Stow_Crock | EQ.Unload_Crock
         then
            return Castle.Props.In_Transfer;
         end if;
         return (if R.Stew > 0 then Castle.Props.On_Pad else Castle.Props.No_Crock);
      end On_Cart;
   begin
      for K in 1 .. Castle.Colony.Cart_Count loop
         declare
            C : constant Castle.Colony.Cart_View := Castle.Colony.Cart_Of (K);
            R : constant Castle.Colony.Cart_Report := Castle.Colony.Report_On_Cart (K);
            --  A porter visiting the first cart has no horse train.
            function At_Board return Castle.Colony.Rail_View is
            begin
               for I in 1 .. Castle.Colony.Members loop
                  if Serf_Of (I) > 0 and then Rail (I).Cart = K then
                     return Rail (I);
                  end if;
               end loop;
               return (others => <>);
            end At_Board;
            W : constant Castle.Colony.Rail_View := At_Board;
            Moving : constant Boolean := W.Cart = K;
            T : constant Castle.Piles.Shares := Cart_Ties (R.Goods (Castle.Colony.Straw), W);
            --  During pickup the inventory still includes the piece in
            --  the worker's hands. Only draw the remainder on the bed.
            function Still_On_Bed return CP.Cart_Freight is
               Goods : Castle.Colony.Per_Kind := On_Board (C, R);
            begin
               if not Cart_Cargo then
                  return CP.Empty_Bed;
               elsif Moving and then not W.Stowing then
                  Goods (W.Kind) := Goods (W.Kind) - W.Count;
               end if;
               return F : CP.Cart_Freight := Cargo (Goods) do
                  F (CP.Bundled_Straw) := T.Full + Boolean'Pos (T.Part > 0.0);
               end return;
            end Still_On_Bed;
            F : constant CP.Cart_Freight := Still_On_Bed;
            --  Fish likewise: those in the hands are drawn from there.
            Catch : constant Natural :=
              (if not Cart_Cargo then 0
               else R.Goods (Castle.Colony.Fish)
                 - (if Moving and then not W.Stowing and then W.Kind in Castle.Colony.Fish then W.Count else 0));
            Meal : constant CP.Crock_State := (if Crock_Poses then On_Cart (R) else CP.No_Crock);
            A : constant Natural := (if C.Horse in Horse_Anim'Range then Horse_Anim (C.Horse) else 0);
            In_Hand : constant Boolean := Shaft_Grips and then C.Horse = 0 and then C.Towed
              and then C.By in Serf_Of'Range and then Serf_Of (C.By) > 0;
         begin
            if C.Here then
               if Cart_Seen (K) and then Wheels_Roll then
                  declare
                     D    : constant Vec3 := C.At_P - Cart_Was (K);
                     Gone : constant Float := D.X * Cos (C.Turn) + D.Y * Sin (C.Turn);
                  begin
                     if abs Gone < 2.0 then                    --  (further in a frame: it was set down somewhere else)
                        Cart_Roll (K) := Float'Remainder (Cart_Roll (K) + Gone / Castle.Props.Wheel_Hub_M,
                                                          2.0 * Ada.Numerics.Pi);
                     end if;
                  end;
               end if;
               Cart_Was (K) := C.At_P;
               Cart_Seen (K) := True;
               if A > 0 then
                  Drawn_By (K) := A;
               elsif Drawn_By (K) > 0
                 and then (C.Towed
                           or else Sqrt ((Castle.Animals.Where (Drawn_By (K)).X - C.At_P.X - Cos (C.Turn) * 2.3) ** 2
                                         + (Castle.Animals.Where (Drawn_By (K)).Y - C.At_P.Y - Sin (C.Turn) * 2.3) ** 2)
                              > 1.9)
               then
                  Drawn_By (K) := 0;                          --  (clear of the shafts, or taken up by hand)
               end if;
               --  The original salt is separate from collected goods. The
               --  kit makes room for fish as it does for a load at the rail.
               CP.Put_Cart (C.At_P, C.Turn,
                            (C.Salt + 39) / 40
                              + (if not Moving and then F = CP.Empty_Bed and then Catch = 0 then C.Loads else 0),
                            Towed => C.Towed, Roll => Cart_Roll (K),
                            Hitched => A > 0 or else Drawn_By (K) > 0 or else C.Down or else C.Swung or else In_Hand,
                            Kit => C.Kit and then not Castle.Colony.Full_Caravan and then (C.Loads = 0 or else CP.Kit_With_Loads),
                            Meal => Meal, Freight => F, Moving => Moving or else Catch > 0,
                            Tied => R.Action not in Castle.Colony.Load_Cart | Castle.Colony.Unload_Cart
                              and then (C.Towed or else not Castle.Colony.Household_Start or else C.Loads > 0),
                            Last_Tie => End_Tie (T), Salt_In_Front => Castle.Colony.Household_Start and then C.Salt > 0);
               Castle.Fish_Stock.Put_On_Cart (C.At_P, C.Turn, Catch,
                                              Front_Full => Front_Taken (C), Has_Pad => Meal /= CP.No_Crock);
               if Castle.Colony.Opening_Packs (K) then
                  declare
                     use Castle.Colony;
                     use type Castle.Caravan.Rack_Load;
                     Left : Castle.Caravan.Stacks := Baggage_Left;
                     Secured : Boolean := True;
                  begin
                     if K = 2 then
                        Secured := C.Towed and then Rack_Work.Shipment.Next = Castle.Caravan.Pail_1;
                     elsif K = Baggage_Cart and then Pitch_By_Hand then
                        for I in 1 .. Members loop
                           declare
                              P : constant Camp_Pack_View := Hand_Pack (I);
                           begin
                              --  The same rolls in the hands and on the bed
                              --  would double up during the lift.
                              if P.From_Rack and then P.Phase = Lift_Pack and then Serf_Of (I) > 0 then
                                 Left (P.Kind) := Left (P.Kind) - P.Items;
                                 Secured := False;
                              end if;
                           end;
                        end loop;
                     end if;
                     CP.Put_Packs (C.At_P, C.Turn, K = Baggage_Cart, Drinking_Water, Left, Secured, Rack_Work.On_Bed);
                  end;
               end if;
               if A > 0 then
                  for Left in Boolean loop
                     Castle.Props.Put_Stretched (Castle.Props.Shaft, Castle.Props.Shaft_Root (C.At_P, C.Turn, Left),
                                                 Castle.Animals.Band_Point (A, Left));
                  end loop;
               elsif not In_Hand and then (Drawn_By (K) > 0 or else C.Down or else C.Swung) then
                  --  (let down to the ground before the cart, the horse being led out from between them; turned about
                  --  by hand, the colony's spec "Turned about by hand": let down on the ground under their ends, which
                  --  on the steps of a path is not the cart's own, and held at its leader's hands' height over it while
                  --  it swings the cart round by them)
                  for Left in Boolean loop
                     declare
                        R  : constant Vec3 := Castle.Props.Shaft_Root (C.At_P, C.Turn, Left);
                        Ex : constant Float := R.X + Cos (C.Turn) * 1.25;
                        Ey : constant Float := R.Y + Sin (C.Turn) * 1.25;
                        Gz : constant Float :=
                          (if C.Down or else C.Swung then Castle.Nav.Surface_Z (Ex, Ey) else -1.0);
                     begin
                        Castle.Props.Put_Stretched
                          (Castle.Props.Shaft, R,
                           (Ex, Ey, (if Gz < 0.0 then C.At_P.Z else Gz) + (if C.Swung then 0.75 else 0.06)));
                     end;
                  end loop;
               end if;
            else
               Cart_Seen (K) := False;
            end if;
         end;
      end loop;
      for K in 1 .. Castle.Colony.Horse_Count loop
         declare
            H : constant Castle.Colony.Horse_View := Castle.Colony.Horse (K);
         begin
            if H.Tied_To > 0 and then Horse_Anim (K) /= 0 then
               Castle.Props.Put_Tether (H.Knot, Castle.Animals.Halter_Point (Horse_Anim (K)),
                                        Castle.Colony.Cart_Of (H.Tied_To).Turn, H.At_P.Z);
            end if;
         end;
      end loop;
   end Show_Cart;

   --  Use the animated noseband for both the rope and the handler's grip.
   procedure Attach_Leads is
   begin
      for I in 1 .. Castle.Colony.Members loop
         declare
            H : constant Natural := Lead_Of (I);
         begin
            if H in Horse_Anim'Range and then Horse_Anim (H) > 0 and then Serf_Of (I) > 0 then
               Castle.Serfs.Hold_Lead (Serf_Of (I), Castle.Animals.Halter_Point (Horse_Anim (H)));
            end if;
         end;
      end loop;
   end Attach_Leads;

   --  Doors (John, 2026-11-17: "Add doors and animations to buildings"): a
   --  leaf of planks in each doorway of a house whose walls stand (two in a
   --  storehouse's two-metre doorways), swung into the house while anyone
   --  is within Door_Near_M of the doorway, shut behind them.  Drawn only:
   --  the doorway is open to walk through as it was, and to the pointer.
   --  Where the wall it hangs in is cut away for the eye, it is not drawn.
   --  --no-doors: none.
   Doors_On     : Boolean := True;
   Doors_Held   : Boolean := False;       --  (--doors-open)
   Trims_On     : Boolean := True;        --  (--no-window-trim: off)
   Gate_Open    : array (1 .. Castle.Colony.Max_Houses, 1 .. 2) of Float := [others => [others => 0.0]];
   Door_Near_M  : constant := Castle.Doors.Near_M;
   Door_Swing_S : constant := Castle.Doors.Swing_S;   --  drawn seconds to open, or to shut
   Door_Open    : array (1 .. Castle.Colony.Max_Houses, 1 .. 2) of Float := [others => [others => 0.0]];
   --  The stable's leaf (John, 2026-11-27: "the stable needs a leaf at it's entrance too"): one leaf in the
   --  entrance on its yard (Castle.Colony.Stable_Doorway), hung and swung as Castle.Doors has it, open while
   --  one of the band is near or a horse that is led or stands in the yard or the building, the horses
   --  taken where they are drawn.  Drawn only, as a house's leaf; hidden where its wall is cleared for the
   --  eye; at what is wanted, with no swing, on the first frame it hangs and after a load.
   --  --no-stable-door: none, the stable as it was (and --no-doors takes it with every other leaf).
   Stable_Door_On   : Boolean := True;
   Stable_Leaf_Open : array (1 .. 2) of Float := [others => -1.0];   --  (under 0: not yet drawn; 2: the other stable's)
   --  (--leaf-stats, a measure printed at the end: the frames it hung, and of them those its line lay
   --  within 0.30 m of a horse's back as drawn (from a quarter of a metre behind its hips to as far before
   --  its withers), within 0.15 m of its neck and head (from its withers to its halter), or within 0.25 m
   --  of one of the band; a run by frames follows the clock and does not repeat, a recording does)
   Leaf_Stats    : Boolean := False;
   Leaf_Frames, Leaf_Moving, Leaf_In_Horse, Leaf_In_Head, Leaf_In_Band : Natural := 0;
   Leaf_Horse_M  : Float := Float'Last;    --  (the nearest a back as drawn came to it, open or opening,
   Leaf_Head_M   : Float := Float'Last;    --  a neck or head,
   Leaf_Off_M    : Float := Float'Last;    --  and a neck or head to what of it is more than 0.25 m from its
                                           --  hinge: nearer than that is the jamb it hangs from)

   --  Buildings drawn turned (John, 2026-11-19: "can't we just \"detatch\" the entire building and
   --  rotate it?"). Draw each hovel and what is in it about the pivot
   --  of its plan (House_Turns). --turn-houses: every hovel, 45 degrees, for looking.
   Turn_Houses : Boolean := False;
   Previous_Turns : Castle.Render.Turn_Cache;
   pragma Compile_Time_Error (Castle.Render.Max_Turns < Castle.Colony.Max_Houses + 2,
                              "Both sheds must turn with all house slots in use");
   procedure Show_Turns is
      use Castle.Colony;
      use type Castle.Buildings.Building_Kind;
      T : Castle.Render.Turn_List (1 .. Castle.Render.Max_Turns);
      N : Natural := 0;

      --  The two shelters can have different angles and bay counts.
      --  Only the active work site's workers still need a construction turn.
      procedure Add_Shelter (S : Shelter_View; Work_Site : Boolean) is
         X0, Y0 : Float := Float'Last;
         X1, Y1 : Float := Float'First;
      begin
         for Bay in 1 .. S.Bedded loop
            Castle.Props.Put_Stall_Bed
              ((S.Corner (1) + S.Corner (2)) * 0.5, (S.Corner (4) + S.Corner (3)) * 0.5,
               S.Pivot, S.Turn, Bay, S.Wear (Bay), S.Dirty (Bay));
         end loop;
         if not S.Turned or else not S.Begun then
            return;
         end if;
         for C of S.Corner loop
            X0 := Float'Min (X0, C.X);  X1 := Float'Max (X1, C.X);
            Y0 := Float'Min (Y0, C.Y);  Y1 := Float'Max (Y1, C.Y);
         end loop;
         N := N + 1;
         T (N) := (X0 => X0 - 0.25, Y0 => Y0 - 0.25, X1 => X1 + 0.25, Y1 => Y1 + 0.25, Z0 => S.Corner (1).Z,
                   Pivot => S.Pivot, Radians => S.Turn, Margin => 0.25, Floor => Castle.Blocks.Footpath,
                   Laid => True, others => <>);
         if Work_Site then
            House_Turns (Stable_K) := (Radians => S.Turn, Pivot => S.Pivot, People => not S.Walked);
            Stable_Box := [T (N).X0, T (N).Y0, T (N).X1, T (N).Y1];
            Stable_Rho := 3.0 + Sqrt (Float'Max (abs (T (N).X0 - S.Pivot.X), abs (T (N).X1 - S.Pivot.X)) ** 2
                                      + Float'Max (abs (T (N).Y0 - S.Pivot.Y), abs (T (N).Y1 - S.Pivot.Y)) ** 2);
         end if;
      end Add_Shelter;

   begin
      House_Turns := [others => <>];
      for K in 1 .. House_Count loop
         declare
            V : constant House_View := House_At (K);
         begin
            if V.Yard_Turned and then N < T'Last then
               --  (a storehouse on a stockyard along its path: its own blocks, eaves and all, about the
               --  point the colony keeps; its floor of plank)
               declare
                  X0, Y0 : Float := Float'Last;
                  X1, Y1 : Float := Float'First;
               begin
                  for C of V.Corner loop
                     X0 := Float'Min (X0, C.X);  X1 := Float'Max (X1, C.X);
                     Y0 := Float'Min (Y0, C.Y);  Y1 := Float'Max (Y1, C.Y);
                  end loop;
                  N := N + 1;
                  T (N) := (X0 => X0 - 0.25, Y0 => Y0 - 0.25, X1 => X1 + 0.25, Y1 => Y1 + 0.25, Z0 => V.Corner (1).Z,
                            Pivot => V.Pivot, Radians => V.Turn, Margin => 0.25, Floor => Castle.Blocks.Plank,
                            Laid => V.Phase not in Ground | Flooring, others => <>);
                  House_Turns (K) := (Radians => T (N).Radians, Pivot => T (N).Pivot, People => V.People_Turned);
               end;
            elsif V.Kind = Castle.Buildings.Granary and then V.Turn /= 0.0 and then N < T'Last then
               --  (a farmstead's granary beside a path at 45 degrees: its blocks and its eaves; its floor is of
               --  its own blocks, and the ground shows under it)
               declare
                  X0, Y0 : Float := Float'Last;
                  X1, Y1 : Float := Float'First;
               begin
                  for C of V.Corner loop
                     X0 := Float'Min (X0, C.X);  X1 := Float'Max (X1, C.X);
                     Y0 := Float'Min (Y0, C.Y);  Y1 := Float'Max (Y1, C.Y);
                  end loop;
                  N := N + 1;
                  T (N) := (X0 => X0 - 0.25, Y0 => Y0 - 0.25, X1 => X1 + 0.25, Y1 => Y1 + 0.25, Z0 => V.Corner (1).Z,
                            Pivot => V.Pivot, Radians => V.Turn, Margin => 0.25, Floor => Castle.Blocks.Plank,
                            Laid => False, others => <>);
                  House_Turns (K) := (Radians => V.Turn, Pivot => V.Pivot, People => V.People_Turned);
               end;
            elsif V.Kind = Castle.Buildings.Hovel and then N < T'Last and then Doorway_Count (K) > 0
              and then (V.Turn /= 0.0 or else Turn_Houses)
            then
               N := N + 1;
               T (N) := Castle.Render.Hovel_Turn (V, Force => Turn_Houses);
               House_Turns (K) := (Radians => T (N).Radians, Pivot => T (N).Pivot,
                                   People => V.People_Turned or else (Turn_Houses and then V.Turn = 0.0));
            end if;
         end;
      end loop;
      Add_Shelter (Stable_Shelter, Work_Site => True);
      if Other_Stable > 0 then
         Add_Shelter (Stable_Shelter (Other_Stable), Work_Site => False);
      end if;
      Castle.Render.Update_Turns (Previous_Turns, T (1 .. N));
      --  (where the blocks of each stand on its pad's row, for the darkening at its feet as it is drawn)
      if N > 0 then
         declare
            --  (a block the land draws, and turns: not a piece, which is drawn as a thing of its own where
            --  it is; a trough's boards darkened the floor of a stall where nothing stood)
            function Stands (Bx, By, Bz : Integer; Fitted : Boolean) return Boolean is
               Blk : constant Castle.Blocks.Block :=
                 (if Fitted then Castle.Edits.Frame_At (Bx, By, Bz) else Castle.World_Blocks.Block_At (Bx, By, Bz));
            begin
               return Castle.Blocks.Seen_Mat (Blk) in Log | Daub | Thatch | Plank;
            end Stands;
         begin
            Castle.Render.Refresh_Turn_Feet (Stands'Access);
         end;
      end if;
   end Show_Turns;

   procedure Show_Doors is
      use Castle.Colony;
      --  The leaf of stable Zs (0: the one the band's building looks to), hung and swung.  Open: how far it
      --  stands open (under 0: not yet drawn).  Stats: counted for --leaf-stats.
      procedure Show_Stable_Leaf (Zs : Natural; Open : in out Float; Stats : Boolean) is
         Door_Of : constant Doorway_View := Stable_Doorway (Zs);
      begin
         if Doors_On and then Stable_Door_On and then Door_Of.Hung then
            declare
               S  : constant Shelter_View := Stable_Shelter (Zs);
               --  (the doorway where it is drawn: who is near it and its leaf go by that)
               D  : constant Doorway_View := Castle.Doors.Turned (Door_Of, S.Pivot, S.Turn);
               Mid : constant Vec3 := Castle.Doors.Middle (D);
               Stood : constant Vec3 := Castle.Doors.Middle (Door_Of);
               People : Castle.Doors.Point_List (1 .. Max_Members);
               Horses : Castle.Doors.Point_List (1 .. Max_Horses);
               Drawn  : array (1 .. Max_Horses) of Boolean := [others => False];
               Np, Nh : Natural := 0;
               Want   : Boolean;
               L      : Castle.Doors.Leaf_Line;
            begin
               for I in 1 .. Members loop
                  if not Dead (I) then
                     Np := Np + 1;
                     People (Np) := Where (I);
                  end if;
               end loop;
               for K in 1 .. Horse_Count loop
                  declare
                     H : constant Horse_View := Horse (K);
                     --  (where it is drawn; before it is, after a load, where the colony has it)
                     P : constant Vec3 := (if Horse_Anim (K) > 0 then Castle.Animals.Where (Horse_Anim (K)) else H.At_P);
                  begin
                     if H.Here and then Castle.Doors.Horse_Opens (H.In_Hand, Stable_Part_At (P.X, P.Y)) then
                        Nh := Nh + 1;
                        Horses (Nh) := P;
                     end if;
                     Drawn (K) := H.Here and then Horse_Anim (K) > 0;
                  end;
               end loop;
               Want := Doors_Held or else Castle.Doors.Wanted (D, People (1 .. Np), Horses (1 .. Nh));
               if Open < 0.0 then
                  Open := (if Want then 1.0 else 0.0);
               else
                  Castle.Doors.Swing (Open, Want, Step_Seconds);
               end if;
               L := Castle.Doors.Stable_Leaf (D, Open);
               --  (the cutaway is asked where the building stands, as of a house's leaf)
               if Castle.Cutaway.Wall_Cover_At (Stood.X, Stood.Y, Stood.Z + 1.0) >= 0.5 then
                  Castle.Props.Put (Castle.Props.Stable_Leaf (L.Mirrored), L.Hinge, L.Yaw);
               end if;
               if Leaf_Stats and then Stats then
                  Leaf_Frames := Leaf_Frames + 1;
                  if Open > 0.0 then
                     Leaf_Moving := Leaf_Moving + 1;
                  end if;
                  if (for some J in 1 .. Np => abs (People (J).Z - Mid.Z) < Castle.Doors.Reach_Z_M
                                               and then Castle.Doors.Clear_Of (L, People (J)) < 0.25)
                  then
                     Leaf_In_Band := Leaf_In_Band + 1;
                  end if;
                  declare
                     Near, Near_Head, Near_Off : Float := Float'Last;
                     Off : Castle.Doors.Leaf_Line := L;
                  begin
                     Off.Hinge := L.Hinge + Normalize (L.Tip - L.Hinge) * 0.25;
                     for K in 1 .. Horse_Count loop
                        if Drawn (K) and then Tools.Speed > 0 then      --  (the colony held still, no animal is posed)
                           declare
                              P  : constant Vec3 := Castle.Animals.Where (Horse_Anim (K));
                              Ps : constant Castle.Deer.Pose := Castle.Animals.Pose_Of (Horse_Anim (K));
                              Hp : constant Vec3 := Castle.Animals.Halter_Point (Horse_Anim (K));
                              F  : constant Vec3 :=
                                Normalize ((Ps.Shoulders.X - Ps.Hips.X, Ps.Shoulders.Y - Ps.Hips.Y, 0.0));
                           begin
                              if abs (P.Z - Mid.Z) < Castle.Doors.Reach_Z_M then
                                 Near := Float'Min (Near, Castle.Doors.Clear_Of (L, Ps.Hips - F * 0.25, Ps.Shoulders + F * 0.25));
                                 Near_Head := Float'Min (Near_Head, Castle.Doors.Clear_Of (L, Ps.Shoulders, Hp));
                                 Near_Off := Float'Min (Near_Off, Castle.Doors.Clear_Of (Off, Ps.Shoulders, Hp));
                              end if;
                           end;
                        end if;
                     end loop;
                     if Near < 0.30 then
                        Leaf_In_Horse := Leaf_In_Horse + 1;
                     end if;
                     if Near_Head < 0.15 then
                        Leaf_In_Head := Leaf_In_Head + 1;
                     end if;
                     if Open > 0.0 then
                        Leaf_Horse_M := Float'Min (Leaf_Horse_M, Near);
                        Leaf_Head_M := Float'Min (Leaf_Head_M, Near_Head);
                        Leaf_Off_M := Float'Min (Leaf_Off_M, Near_Off);
                     end if;
                  end;
               end if;
            end;
         else
            Open := -1.0;
         end if;
      end Show_Stable_Leaf;
   begin
      for K in 1 .. House_Count loop
         if Doors_On and then House_At (K).Phase in Roofing | Trimming | Yard | Standing then
            for N in 1 .. Natural'Min (2, Doorway_Count (K)) loop
               declare
                  D    : constant Doorway_View := Doorway_At (K, N);
                  Mid  : constant Vec3 := D.Foot + D.Along * (D.Width / 2.0);
                  --  (who is near it: where it is drawn, of a house walked where it is drawn)
                  function Seen_Mid return Vec3 is
                     Q : Vec3 := Mid;
                     A : Float := 0.0;
                  begin
                     if K in House_Turns'Range and then not House_Turns (K).People then
                        Through_Turn (K, Q, A);
                     end if;
                     return Q;
                  end Seen_Mid;
                  Near_P : constant Vec3 := Seen_Mid;
                  Near : constant Boolean :=
                    (for some I in 1 .. Members =>
                       not Dead (I) and then abs (Where (I).Z - Near_P.Z) < 1.5
                       and then (Where (I).X - Near_P.X) ** 2 + (Where (I).Y - Near_P.Y) ** 2 < Door_Near_M ** 2);
                  Open : Float renames Door_Open (K, N);
                  Two  : constant Boolean := D.Width > 1.25;
                  --  a leaf hung at Hinge, lying along Shut when it is shut
                  procedure Leaf (Hinge, Shut : Vec3; Swing : Float) is
                     Dir : constant Vec3 := Shut * Cos (Swing) + D.Inward * Sin (Swing);
                  begin
                     --  (its straps outside: the look whose ledges are on the side that is inward here)
                     Put_In_House
                       (K, Castle.Props.Door_Leaf (Mirrored => Shut.X * D.Inward.Y - Shut.Y * D.Inward.X < 0.0),
                        Hinge, Arctan (Dir.Y, Dir.X));
                  end Leaf;
               begin
                  Open := Float'Max (0.0, Float'Min (1.0, Open + (if Near or else Doors_Held then 1.0 else -1.0) * Step_Seconds / Door_Swing_S));
                  if Castle.Cutaway.Wall_Cover_At (Mid.X, Mid.Y, Mid.Z + 1.0) >= 0.5 then
                     declare
                        --  (eased; a little past square, back toward the wall inside)
                        A : constant Float := (Open * Open * (3.0 - 2.0 * Open)) * 1.75;
                     begin
                        Leaf (D.Foot, D.Along, A);
                        if Two then
                           Leaf (D.Foot + D.Along * D.Width, D.Along * (-1.0), A);
                        end if;
                     end;
                  end if;
               end;
            end loop;
         end if;
         --  The trim round its windows (John, 2026-11-19: "Thin trim around the tops and side(s)"): a
         --  strip of plank up each side of the opening and across its top, on the wall's outer face.
         --  On every house's windows, whenever it was begun.  --no-window-trim: none.
         if Trims_On and then House_At (K).Phase in Roofing | Trimming | Yard | Standing then
            for N in 1 .. Window_Count (K) loop
               declare
                  D   : constant Doorway_View := Window_At (K, N);
                  Mid : constant Vec3 := D.Foot + D.Along * (D.Width / 2.0);
                  --  (the look's -Y is outward: hung from whichever corner makes it so)
                  Flip : constant Boolean := D.Along.X * D.Inward.Y - D.Along.Y * D.Inward.X < 0.0;
                  Dir  : constant Vec3 := (if Flip then D.Along * (-1.0) else D.Along);
               begin
                  if Castle.Cutaway.Wall_Cover_At (Mid.X, Mid.Y, Mid.Z + 0.1) >= 0.5 then
                     Put_In_House (K, Castle.Props.Window_Trim (Tall => D.Height > 0.6),
                                   (if Flip then D.Foot + D.Along * D.Width else D.Foot), Arctan (Dir.Y, Dir.X));
                     --  and on the wall's inner face (John, 2026-11-19: "Trim width yes inside the house
                     --  too"): the same strips hung from the opening's other corner, turned about
                     Put_In_House (K, Castle.Props.Window_Trim (Tall => D.Height > 0.6),
                                   (if Flip then D.Foot else D.Foot + D.Along * D.Width), Arctan (-Dir.Y, -Dir.X));
                  end if;
               end;
            end loop;
         end if;
         --  The leaves of a stockyard's gateways (John, 2026-11-19: "yeah add the leafs on the gateways"):
         --  hung from the storehouse's corner and from the gateway's post once that is raised, swung
         --  into the yard while anyone is near or the cart is; a gateway under 1.9 m has one leaf (a gap
         --  beside it), under 0.95 m none.  Drawn only.
         if Doors_On then
            for N in 1 .. Gateway_Count (K) loop
               declare
                  D    : constant Doorway_View := Gateway_At (K, N);
                  Mid  : constant Vec3 := D.Foot + D.Along * (D.Width / 2.0);
                  Crt  : constant Cart_View := Cart;
                  Near : constant Boolean :=
                    (for some I in 1 .. Members =>
                       not Dead (I) and then abs (Where (I).Z - Mid.Z) < 1.5
                       and then (Where (I).X - Mid.X) ** 2 + (Where (I).Y - Mid.Y) ** 2 < Door_Near_M ** 2)
                    or else (Crt.Here and then (Crt.At_P.X - Mid.X) ** 2 + (Crt.At_P.Y - Mid.Y) ** 2 < 2.5 ** 2);
                  Open : Float renames Gate_Open (K, N);
                  procedure Leaf (Hinge, Shut : Vec3; Swing : Float) is
                     Dir : constant Vec3 := Shut * Cos (Swing) + D.Inward * Sin (Swing);
                  begin
                     Castle.Props.Put
                       (Castle.Props.Gate_Leaf (Mirrored => Shut.X * D.Inward.Y - Shut.Y * D.Inward.X < 0.0),
                        Hinge, Arctan (Dir.Y, Dir.X));
                  end Leaf;
               begin
                  Open := Float'Max (0.0, Float'Min (1.0, Open + (if Near or else Doors_Held then 1.0 else -1.0)
                                                             * Step_Seconds / Door_Swing_S));
                  if D.Hung and then D.Width >= 0.95 then
                     declare
                        A : constant Float := (Open * Open * (3.0 - 2.0 * Open)) * 1.75;
                     begin
                        if N = 1 or else D.Width >= 1.9 then
                           --  (from its post: the left gateway's is at its far end from the storehouse)
                           Leaf ((if N = 1 then D.Foot else D.Foot + D.Along * D.Width),
                                 (if N = 1 then D.Along else D.Along * (-1.0)), A);
                        end if;
                        if N = 2 or else D.Width >= 1.9 then
                           --  (from the storehouse's corner)
                           Leaf ((if N = 1 then D.Foot + D.Along * D.Width else D.Foot),
                                 (if N = 1 then D.Along * (-1.0) else D.Along), A);
                        end if;
                     end;
                  end if;
               end;
            end loop;
         end if;
      end loop;
      Show_Stable_Leaf (0, Stable_Leaf_Open (1), Stats => True);
      if Other_Stable > 0 then               --  (the other's, where two stand)
         Show_Stable_Leaf (Other_Stable, Stable_Leaf_Open (2), Stats => False);
      else
         Stable_Leaf_Open (2) := -1.0;
      end if;
   end Show_Doors;

   --  F6: where each member is going.
   --  The beds of straw: each one's by the fire, where it made it, and the
   --  one in each house that has one; a bed lies back from where its
   --  sleeper's feet are, away from the fire (in a house, toward its door).
   --  What of a stockyard is drawn as its design has it (Castle.Colony.Yard_Pieces; their blocks
   --  are not drawn: Castle.Blocks.Piece): a turned one's rails and gateway planks, each a piece from
   --  end to end; its coverings' roofs as far as smoothed, each of metre tiles in the plane through
   --  its front and back edges, with a rounded edge all round (none where it meets the next).
   procedure Show_Yard_Pieces is
      use Castle.Colony;
      function Unit (V : Vec3) return Vec3 is
         L : constant Float := Sqrt (V.X * V.X + V.Y * V.Y + V.Z * V.Z);
      begin
         return (if L > 1.0E-6 then V * (1.0 / L) else (1.0, 0.0, 0.0));
      end Unit;
      function Cross (A, B : Vec3) return Vec3 is
        ((A.Y * B.Z - A.Z * B.Y, A.Z * B.X - A.X * B.Z, A.X * B.Y - A.Y * B.X));
      function Flat (A, B : Vec3) return Float is (Sqrt ((B.X - A.X) ** 2 + (B.Y - A.Y) ** 2));
      --  (a piece a metre long laid from A to B: its X stretched to the length, its Z up as near as can be)
      procedure Lay (L : Castle.Figures.Look_Id; A, B : Vec3; Up : Vec3 := (0.0, 0.0, 1.0)) is
         X : constant Vec3 := B - A;
         Y : constant Vec3 := Unit (Cross (Up, X));
         Z : constant Vec3 := Unit (Cross (X, Y));
      begin
         Castle.Props.Put_In (L, (X => X, Y => Y, Z => Z, O => A));
      end Lay;
      V : House_View;
   begin
      --  (the fence of a stable beside a path at 45 degrees: its rails, straight from post to post)
      if Stable > 0 then
         declare
            P : constant Yard_Pieces_View := Pen_Rails;
         begin
            for R in 1 .. P.N_Rails loop
               Lay (Castle.Props.Rail (False), P.Rails (R).A, P.Rails (R).B);
            end loop;
         end;
      end if;
      if Other_Stable > 0 then               --  (the other's, where two stand)
         declare
            P : constant Yard_Pieces_View := Pen_Rails (Other_Stable);
         begin
            for R in 1 .. P.N_Rails loop
               Lay (Castle.Props.Rail (False), P.Rails (R).A, P.Rails (R).B);
            end loop;
         end;
      end if;
      for K in 1 .. House_Count loop
         V := House_At (K);
         if Castle.Buildings."=" (V.Kind, Castle.Buildings.Storehouse)
           or else Castle.Buildings."/=" (V.Bay, Castle.Buildings.No_Bay)
         then
            declare
               Bay : constant Boolean := Castle.Buildings."/=" (V.Bay, Castle.Buildings.No_Bay);
               P : constant Yard_Pieces_View := Yard_Pieces (K);
            begin
               for R in 1 .. P.N_Rails loop
                  if not Bay or else Castle.Cutaway.Piece_Cover (K, P.Rails (R).A, P.Rails (R).B) >= 0.5 then
                     Lay (Castle.Props.Rail (P.Rails (R).Plank), P.Rails (R).A, P.Rails (R).B);
                  end if;
               end loop;
               for C in 1 .. P.N_Roofs loop
                  declare
                     Rf : Yard_Roof renames P.Roofs (C);
                     Along : constant Vec3 := Rf.Front_R - Rf.Front_L;
                     Part  : constant Float := Float (Rf.Smoothed) / Float (Integer'Max (1, Rf.Rows));
                     Whole : constant Boolean := Rf.Smoothed >= Rf.Rows;
                     Down  : constant Vec3 := (Rf.Back_L - Rf.Front_L) * Part;   --  (as far back as it is smoothed)
                     N_U   : constant Positive := Integer'Max (1, Integer (Float'Rounding (Flat (Rf.Front_L, Rf.Front_R))));
                     N_V   : constant Positive :=
                       Integer'Max (1, Integer (Float'Rounding (Flat (Rf.Front_L, Rf.Front_L + Down))));
                     --  (the roof's frame kept right-handed with its top's normal up: from the front's left
                     --  corner along it, or from its right corner back along it; a frame turned inside out
                     --  draws a box's insides)
                     Flip  : constant Boolean := Cross (Along, Down).Z < 0.0;
                     O0    : constant Vec3 := (if Flip then Rf.Front_R else Rf.Front_L);
                     Xu    : constant Vec3 := Along * ((if Flip then -1.0 else 1.0) / Float (N_U));
                     Yv    : constant Vec3 := Down * (1.0 / Float (N_V));
                     Zn    : constant Vec3 := Unit (Cross (Xu, Yv));
                     Sink  : constant Vec3 := Zn * (-0.11);     --  (the rounded edge's middle, a little under the top)
                     --  (which pieces of the rounded edge are the narrower, Castle.Props.Cover_Thatch: every
                     --  second metre along the row of coverings, counted from the first one's corner, so that
                     --  where two coverings meet the edge goes on as one; along the back the other way round,
                     --  and down an end from the other of its front corner's: at no corner do two of one width
                     --  end in each other)
                     Row_O : constant Vec3 := P.Roofs (1).Front_L;
                     Row_D : constant Vec3 := Unit (P.Roofs (1).Front_R - P.Roofs (1).Front_L);
                     function Along_Row (Q : Vec3) return Float is
                       ((Q.X - Row_O.X) * Row_D.X + (Q.Y - Row_O.Y) * Row_D.Y);
                     function Inner_Of (I : Natural) return Boolean is
                       (Castle.Props.Cover_Thatch
                        and then Integer (Float'Floor
                                            (Float'Min (Along_Row (O0 + Xu * Float (I)), Along_Row (O0 + Xu * Float (I + 1)))
                                             + 0.5)) mod 2 /= 0);
                  begin
                     --  (the look is 3 m along and 2.1 m down: stretched to the roof, its normal a unit; its
                     --  X from the far end of the front back along it, so that X, the normal and the slope
                     --  are a right-handed frame)
                     Castle.Props.Put_In
                       (Castle.Props.Thatch_Tile,
                        (X => Xu * (-Float (N_U) / 3.0), Y => Zn,
                         Z => Down * (1.0 / 2.1), O => O0 + Xu * Float (N_U)));
                     for I in 0 .. N_U - 1 loop
                        Lay (Castle.Props.Thatch_Roll (Inner_Of (I)),
                             O0 + Xu * Float (I) + Sink, O0 + Xu * Float (I + 1) + Sink, Zn);
                        if Whole then
                           Lay (Castle.Props.Thatch_Roll (Castle.Props.Cover_Thatch and then not Inner_Of (I)),
                                O0 + Down + Xu * Float (I) + Sink, O0 + Down + Xu * Float (I + 1) + Sink, Zn);
                        end if;
                     end loop;
                     --  (its ends: none where it meets the next covering, the two one roof)
                     for Side in 1 .. 2 loop
                        declare
                           E : constant Vec3 := (if Side = 1 then Rf.Front_L else Rf.Front_R);
                           Meets : Boolean := False;
                        begin
                           for D in 1 .. P.N_Roofs loop
                              if D /= C and then (Flat (E, P.Roofs (D).Front_L) < 0.1 or else Flat (E, P.Roofs (D).Front_R) < 0.1)
                              then
                                 Meets := True;
                              end if;
                           end loop;
                           if not Meets then
                              declare
                                 --  (the front edge's piece at this corner)
                                 At_Corner : constant Boolean := Inner_Of ((if Flat (E, O0) < 0.1 then 0 else N_U - 1));
                              begin
                                 for J in 0 .. N_V - 1 loop
                                    Lay (Castle.Props.Thatch_Roll
                                           (Castle.Props.Cover_Thatch and then (At_Corner xor (J mod 2 = 0))),
                                         E + Yv * Float (J) + Sink, E + Yv * Float (J + 1) + Sink, Zn);
                                 end loop;
                              end;
                           end if;
                        end;
                     end loop;
                  end;
               end loop;
            end;
         end if;
      end loop;
   end Show_Yard_Pieces;

   --  The stockhand can arrive before the builders finish the earth.
   --  Keep the near side of each stack behind the future front wall.
   procedure Show_Site_Materials (H : Positive) is
      use Castle.Colony;
      package P renames Castle.Piles;
   begin
      for Kind in P.Goods loop
         declare
            St : constant Site_Stack := Site_Stack_At (H, Kind);
         begin
            if St.Ready and then St.Blocks > 0 then
               case Kind is
                  when P.Logs =>
                     P.Put (St.Bed, Kind, St.Blocks, Planks_Per_Log, Board => Lay_Blocks);
                  when P.Sheaves =>
                     declare
                        Hand : Natural := 0;
                     begin
                        for I in 1 .. Members loop
                           if Serf_Of (I) > 0 and then Pile_Load (I).Site = H and then Pile_Load (I).Kind = Straw then
                              Hand := I;
                              exit;
                           end if;
                        end loop;
                        if Hand > 0 then
                           Still_Tied (St.Bed, Open_Ties (St.Bed, Pile_Load (Hand)));
                        else
                           P.Put (St.Bed, Kind, St.Blocks, Thatch_Per_Sheaf * Carry_Limit (Straw));
                        end if;
                     end;
                  when P.Stones =>
                     P.Put (St.Bed, Kind, St.Blocks, Wall_Per_Stone);
               end case;
            end if;
         end;
      end loop;
   end Show_Site_Materials;

   --  The spare deliveries fit along the back wall of the unfinished
   --  bunkhouse. Use the visible corners so the stacks stay inside a
   --  turned bay, away from the front entrance and the cart approach.
   procedure Show_Camp_Materials (H : Positive; V : Castle.Colony.House_View) is
      use Castle.Colony;
      Site : constant Site_View := Site_Progress (H);
      Logs : constant Natural := Site.Spare_Wood / Planks_Per_Log;
      Boards : constant Natural := (Site.Spare_Wood mod Planks_Per_Log + Lay_Blocks - 1) / Lay_Blocks;
      Sheaves : constant Natural := Site.Spare_Straw / Thatch_Per_Sheaf;
      Width : constant Vec3 := V.Drawn (3) - V.Drawn (4);
      Along : constant Vec3 := Normalize (Width);
      Side : constant Vec3 := (-Along.Y, Along.X, 0.0);
      Back : constant Vec3 := V.Drawn (4) + Normalize (V.Drawn (1) - V.Drawn (4)) * 0.95;
      Timber : constant Vec3 := Back + Width * 0.24;
      Straw_At : constant Vec3 := Back + Width * 0.76;
      Yaw : constant Float := Arctan (Along.Y, Along.X);
   begin
      if Site.Frame.Blocks > 0 then
         Castle.Wrights.Show_Gable (Site.Frame, Building_Work (Site.Builder).Progress);
      end if;
      if Logs > 0 then
         Log_Stack (Timber, Yaw, Logs, Across => 3, Rows => 3);
      end if;
      --  A split log becomes up to six short boards, one per bout.
      for K in 1 .. Boards loop
         Castle.Props.Put_In
           (Castle.Props.Rail (Plank => True),
            (X => Along, Y => Side * 0.84, Z => (0.0, 0.0, 0.24),
             O => Timber + Along * (0.67 + 0.04 * Float (K mod 2)) + Side * (if K mod 2 = 0 then 0.11 else -0.11)
               + (0.0, 0.0, 0.03 + 0.06 * Float ((K - 1) / 2))));
      end loop;
      if Sheaves > 0 then
         Prop_Stack (Castle.Props.Sheaf, Straw_At, Yaw, Sheaves, 3, 0.27, 0.23, Rows => 3);
      end if;
      if Site.Spare_Straw mod Thatch_Per_Sheaf > 0 then
         Castle.Props.Put (Castle.Props.Straw_Bunch, Straw_At - Along * 0.85 - (0.0, 0.0, 0.0275), Yaw);
      end if;
   end Show_Camp_Materials;

   --  Draw the bundle once. Move between the trestle, the supporting
   --  palm and the destination on the delivery hand's own work clock.
   procedure Show_Furniture (H : Natural; P : Vec3; Done : Float; Hand : Natural := 0;
                             Lift : Float := 0.0; Kind : Castle.Equipment.Furniture := Castle.Equipment.Make_Table;
                             Inverted : Boolean := False;
                             Rack : Castle.Colony.Furniture_Rack := (others => <>)) is
      use type Castle.Equipment.Project;
      Stool : constant Boolean := Kind = Castle.Equipment.Make_Stool;
      Smoker : constant Boolean := Kind = Castle.Equipment.Make_Smoking_Rack;
      Up : constant Vec3 := (0.0, 0.0, 1.0);
      Point : Vec3 := P;
      X : Vec3 := (if Rack.Ready then Cross (Rack.Into, Up)
                   elsif H = 0 then (1.0, 0.0, 0.0)
                   elsif Smoker and then not Inverted then Castle.Colony.Fisheries.Layout (H).U
                   elsif Kind = Castle.Equipment.Make_Shelves then Cross (Castle.Colony.Bed_Axis (H), Up)
                   else Cross (Castle.Colony.Bench_Across (H), Up));
      A : Float := Heading_Of (X, 0.0);
   begin
      if H > 0 and then House_Turns (H).People then
         Through_Turn (H, Point, A);
      end if;
      if Hand > 0 and then Serf_Of (Hand) > 0 and then Lift > 0.0 then
         declare
            S : constant Positive := Serf_Of (Hand);
            T : constant Float := Lift * Lift * (3.0 - 2.0 * Lift);
            Turn : constant Float := Castle.Serfs.Heading (S) - A;
            Support : constant Vec3 :=
              (if Stool then Castle.Serfs.Log_Rest (S, Grip_Width (True), Castle.Props.Stool_Half_Length)
               elsif Smoker then Castle.Serfs.Log_Rest (S, Castle.Hut_Fittings.Parcel_Half_M)
               else Castle.Serfs.Log_Rest (S, Grip_Width (False)));
         begin
            Point := Point + (Support - Point) * T;
            --  Both ends are alike. Take the shorter turn to the shoulder.
            A := A + 0.5 * Arctan (Sin (2.0 * Turn), Cos (2.0 * Turn)) * T;
         end;
      end if;
      X := (Cos (A), Sin (A), 0.0);
      if Smoker then
         Castle.Hut_Fittings.Put_Parcel ((X, Cross (Up, X), Up, Point), Done);
      elsif Kind = Castle.Equipment.Make_Shelves then
         declare
            --  Carry it flat with the pegs up. Roll the backboard
            --  against the wall as the carrier reaches the bed.
            T : constant Float := (if Inverted then 1.0 else Lift * Lift * (3.0 - 2.0 * Lift));
            Arc : constant Float := 0.5 * Ada.Numerics.Pi * T;
            Y : constant Vec3 := Cross (Up, X) * Cos (Arc) - Up * Sin (Arc);
         begin
            Castle.Props.Put_Tool_Shelf ((X, Y, Cross (X, Y), Point + Up * (0.335 * T)));
         end;
      elsif Stool then
         declare
            --  Carry it by the flat seat. Keep that face on the palm
            --  until the worker turns the legs away from the table.
            T : constant Float := (if Inverted then 1.0 else Lift * Lift * (3.0 - 2.0 * Lift));
            Arc : constant Float := Ada.Numerics.Pi * T;
            Y : constant Vec3 := Cross (Up, X);
            Z : constant Vec3 := Up * Cos (Arc) - Y * Sin (Arc);
         begin
            Point := Point + Up * (0.18 + 0.18 * T) - Z * (0.18 * (1.0 - T));
            Castle.Props.Put_Stool ((X, Cross (Z, X), Z, Point));
         end;
      else
         Castle.Props.Put_Table ((X, Cross (Up, X), Up, Point), Done);
      end if;
   end Show_Furniture;

   procedure Show_Hearth (H : Positive) is
      use Castle.Props;
      Up : constant Vec3 := (0.0, 0.0, 1.0);
      Ground : Vec3 := Castle.Colony.Hearth_Place (H);
      Direction : Float := Heading_Of (Cross (Castle.Colony.Bench_Across (H), Up), 0.0);
      X : Vec3;
      Phase : constant Float := Castle.Colony.Hearth_Tend (H);
      State : constant Hearth_State := Hearth_At (Castle.Colony.Hearth_Hours (H), Phase);
   begin
      if House_Turns (H).People then
         Through_Turn (H, Ground, Direction);
      end if;
      X := (Cos (Direction), Sin (Direction), 0.0);
      Put_Hearth ((X, Cross (Up, X), Up, Ground), State, Phase);
      if State /= Hearth_Cold then
         Castle.Render.Add_Light (Ground + Cross (Up, X) * Hearth_Spill_M + Up * 0.15, Hearth_Strength (State),
                                  Reach_M => Hearth_Reach_M, Secondary => True);
      end if;
   end Show_Hearth;

   Tents : Castle.Colony.Tent_List;
   procedure Show_Beds is
      use Castle.Colony;
      Delivery : constant Table_View := Table_Delivery;
      --  Lay out one row at a time. Each roll leaves its own slot,
      --  rises over the sideboard, then turns onto the bearer's shoulder.
      procedure Show_Bundle (P : Camp_Pack_View; T : Tent_View; Raising : Float) is
         use Castle.Caravan;
         Up : constant Vec3 := (0.0, 0.0, 1.0);
         function Ease (V : Float) return Float is
           (if V <= 0.0 then 0.0 elsif V >= 1.0 then 1.0 else V * V * (3.0 - 2.0 * V));
         S : constant Natural := (if P.Hand > 0 then Serf_Of (P.Hand) else 0);
         Spare : constant Boolean := T.Transfer = Carry_Pitch and then T.Occupied = 0;
      begin
         if P.Phase = On_Rack or else (P.Phase = Collect_Pack and then P.From_Rack)
           or else (P.Phase = In_Camp and then
                      ((P.Kind = Poles and then not Spare)
                       or else (P.Kind = Fly and then (Raising >= 0.64 or else T.Folded >= Castle.Canvas.Roof_Down))))
           or else (P.Kind = Poles and then not Spare and then P.Phase = Set_Pack and then P.Progress >= Lowering (P.Kind))
         then
            return;
         end if;
         for J in 1 .. P.Items loop
            declare
               Offset : constant Vec3 := Up * (Roll_M * Float (J - 1));
               Base : Vec3 := P.Place + Offset;
               A : Float := P.Turn;
            begin
               if S > 0 and then (P.Phase = Lift_Pack
                                  or else (P.Phase = Set_Pack and then P.Progress < Lowering (P.Kind)))
               then
                  declare
                     F : constant Castle.Poses.Frame := Castle.Serfs.Rail_Load (S);
                  begin
                     Base := F.O + Offset;
                     A := Heading_Of (F.X, A);
                  end;
               elsif S > 0 and then P.Phase = Carry_Pack then
                  Base := Castle.Serfs.Log_Rest
                    (S, Grip (P.Kind), (case P.Kind is when Fly => 0.395, when Poles => 1.24, when Blankets => 0.32))
                    + Offset;
                  A := Castle.Serfs.Heading (S);
               end if;
               if Spare and then (P.Phase = In_Camp or else (P.Phase = Set_Pack and then P.Progress >= Lowering (P.Kind))) then
                  Base := Base + T.Outward * (case P.Kind is when Fly => 0.0, when Poles => 0.45, when Blankets => 0.90);
               elsif P.Kind = Blankets and then P.Phase in Set_Pack | In_Camp then
                  declare
                     --  A folded blanket at each foot. Straw pallets
                     --  raise the rolls ten centimetres as they arrive.
                     Foot : constant Vec3 := T.Centre - T.Outward * 1.05 +
                       T.Across * ((Float (J) - 0.5 * Float (T.Places + 1)) * Tent_Spacing);
                     Bedded : constant Boolean := T.Pallets (J) /= 0;
                     End_P : constant Vec3 := Foot + T.Outward * 0.26 + Up * (if Bedded then 0.10 else 0.0);
                     U : constant Float := (if P.Phase = In_Camp then 1.0
                                            else Ease ((P.Progress - 0.42 - 0.10 * Float (J - 1)) / 0.28));
                  begin
                     Base := Base + (End_P - Base) * U + Up * (0.52 * U * (1.0 - U));
                  end;
               end if;
               if P.Kind /= Blankets or else P.Phase /= In_Camp or else not T.Rolled (J) then
                  Castle.Props.Put_Pack (Base, A, P.Kind);
               end if;
            end;
         end loop;
      end Show_Bundle;
      procedure Show_Stock (H : Positive) is
         use type Castle.Equipment.Project;
         Rack : constant Furniture_Rack := Finished_Rack (H);
         Wide : constant Furniture_Rack := Finished_Rack (H, Castle.Equipment.Make_Smoking_Rack);
         Up : constant Vec3 := (0.0, 0.0, 1.0);
      begin
         if Rack.Ready then
            Castle.Props.Put_Rack_Top ((Cross (Rack.Into, Up), Rack.Into, Up, Rack.Centre));
            for Kind in Castle.Equipment.Household_Piece loop
               if Furniture_Store (Kind) = H and then
                 not (Delivery.From_Store = H and then Delivery.Kind = Kind)
               then
                  Show_Furniture (0, Furniture_Place (Rack, Kind), 0.0, Kind => Kind,
                                  Inverted => True, Rack => Rack);
               end if;
            end loop;
         end if;
         if Wide.Ready then
            declare
               Kind : constant Castle.Equipment.Furniture := Castle.Equipment.Make_Smoking_Rack;
            begin
               Castle.Props.Put_Rack_Top ((Cross (Wide.Into, Up), Wide.Into, Up, Wide.Centre), Wide => True);
               if Furniture_Store (Kind) = H and then
                 not (Delivery.From_Store = H and then Delivery.Kind = Kind)
               then
                  Show_Furniture (0, Furniture_Place (Wide, Kind), 0.0, Kind => Kind,
                                  Inverted => True, Rack => Wide);
               end if;
            end;
         end if;
      end Show_Stock;
      procedure Show_Shelf (H : Positive; Second : Boolean; I : Natural) is
         package EQ renames Castle.Equipment;
         use type EQ.Tool;
         Up : constant Vec3 := (0.0, 0.0, 1.0);
         W : EQ.Hand_Work;
      begin
         if not Has_Shelf (H, Second) then
            return;
         end if;
         Show_Furniture (H, Shelf_Place (H, Second), 1.0, Kind => EQ.Make_Shelves);
         if I = 0 then
            return;
         end if;
         W := Kitchen_And_Kit (I);
         for T in EQ.Tool loop
            if Shelved_Kit (I) (T) and then not
              (Castle.Hand_Tools.Off_Peg (W) and then W.Which = T)
            then
               declare
                  Point : Vec3 := Shelf_Hook (H, Second, T);
                  A : Float := Heading_Of (Bed_Axis (H), 0.0);
                  Inward, Along : Vec3;
               begin
                  if House_Turns (H).People then
                     Through_Turn (H, Point, A);
                  end if;
                  Inward := (Cos (A), Sin (A), 0.0);
                  Along := Cross (Inward, Up);
                  Castle.Props.Put_Tool (T, (Inward, Along * (-1.0), Up, Point));
                  if T = EQ.Bow then
                     Castle.Props.Put_In (Castle.Props.Quiver,
                       (Inward, Along * (-1.0), Up, Point + Along * EQ.Hook_Spacing - Up * Castle.Props.Quiver_Mouth_M));
                  end if;
               end;
            end if;
         end loop;
      end Show_Shelf;
      procedure Open_Mat (Stroke : Pallet_Stroke) is
         F : Castle.Poses.Frame := Stroke.Bed;
         Contact : Vec3 := Stroke.Contact;
         Yaw : Float := 0.0;
      begin
         if Stroke.Turn > 0 then
            Through_Turn (Stroke.Turn, Contact, Yaw);
            Yaw := Arctan (F.X.Y, F.X.X);
            Through_Turn (Stroke.Turn, F.O, Yaw);
            F.X := (Cos (Yaw), Sin (Yaw), 0.0);
            F.Y := Cross (F.Z, F.X);
         end if;
         declare
            Lay : constant Castle.Pallets.Opening :=
              Castle.Pallets.Unroll (F, Contact, Hand_Share (Stroke.Work.Sheaves), Stroke.Work.Progress);
         begin
            if Lay.Laid then
               Castle.Props.Put_In (Castle.Props.Pallet_Body, Lay.Mat);
            end if;
            Castle.Props.Put_In (Castle.Props.Pallet_Roll, Lay.Roll);
         end;
      end Open_Mat;

      procedure Bed (Feet, Toward : Vec3; House : Natural := 0; Worker : Natural := 0) is
         Dx : constant Float := Toward.X - Feet.X;
         Dy : constant Float := Toward.Y - Feet.Y;
         L  : constant Float := Sqrt (Dx * Dx + Dy * Dy);
      begin
         if L > 0.01 then
            if Worker = 0 then
               Put_In_House (House, Castle.Props.Pallet, Castle.Pallets.Rest (Feet, Toward).O, Arctan (Dy, Dx));
            else
               Open_Mat (Making (Worker));
            end if;
            --  A mat on a step rests on two light rails. Only show
            --  the legs on the low side. A level mat needs none.
            if House = 0 then
               declare
                  Along : constant Vec3 := (Dx / L, Dy / L, 0.0);
                  Across : constant Vec3 := (-Along.Y, Along.X, 0.0);
                  Centre : constant Vec3 := Feet - Along * 1.05 - (0.0, 0.0, 0.027);
                  Sides : constant array (1 .. 2) of Float := [-1.0, 1.0];
               begin
                  for Side of Sides loop
                     declare
                        Mid : constant Vec3 := Centre + Across * (0.31 * Side);
                        Raised : Boolean := False;
                     begin
                        for End_X of Sides loop
                           declare
                              Top : constant Vec3 := Mid + Along * (0.82 * End_X);
                              Z : constant Float := Castle.Serfs.Ground_At (Top.X, Top.Y, Feet.Z);
                           begin
                              if Z in Feet.Z - 0.51 .. Feet.Z - 0.20 then
                                 Castle.Props.Put_Stretched (Castle.Props.Shaft, (Top.X, Top.Y, Z), Top);
                                 Raised := True;
                              end if;
                           end;
                        end loop;
                        if Raised then
                           Castle.Props.Put_Stretched (Castle.Props.Shaft, Mid - Along * 0.90, Mid + Along * 0.90);
                        end if;
                     end;
                  end loop;
               end;
            end if;
         end if;
      end Bed;
   begin
      for K in Tents'Range loop
         declare
            T : Tent_View renames Tents (K);
            Raising : Float := (if T.Pitched then Float'Max (0.0, 1.0 - T.Folded / Castle.Canvas.Roof_Down) else 0.0);
         begin
            if Pitch_By_Hand and then Camp_State.Built then
               declare
                  Load : constant Camp_Pack_View := Camp_Pack (Castle.Caravan.Poles, K);
               begin
                  if Load.Phase = Set_Pack and then (T.Transfer /= Carry_Pitch or else T.Occupied > 0) then
                     Raising := Float'Max (0.0, (Load.Progress - 0.24) / 0.76);
                  end if;
               end;
               for Kind in Castle.Caravan.Camp_Load loop
                  Show_Bundle (Camp_Pack (Kind, K), T, Raising);
               end loop;
            end if;
            if T.Folded >= Castle.Canvas.Roof_Down or else (Raising > 0.0 and then (T.Bedded > 0 or else Pitch_By_Hand)) then
               Castle.Props.Put_Tent
                 ((T.Outward, T.Across, (0.0, 0.0, 1.0), T.Centre), Float (T.Places) * Tent_Spacing,
                  Tent_Depth, K, Castle.Cutaway.Cover_At (T.Centre.X, T.Centre.Y, T.Centre.Z + 1.0) < 0.5,
                  Packed => (if not Pitch_By_Hand and then T.Folded = 1.0 then T.Bedded else 0),
                  Folding => (if Pitch_By_Hand then T.Folded else 0.0), Rolled => T.Rolled,
                  Outside => T.Outside, Raising => Raising,
                  Ground => Castle.Serfs.Ground_At'Access);
            end if;
         end;
      end loop;
      for I in 1 .. Members loop
         declare
            B : constant Bed_View := Camp_Bed (I);
            Mat : Pallet_Stroke renames Making (I);
         begin
            if Mat.Work.Resident > 0 and then Mat.Work.Progress >= Castle.Pallets.Unbind then
               if Mat.Work.House = 0 then
                  Bed (Mat.Work.Place.Feet, Mat.Work.Place.Toward, Worker => I);
               else
                  Open_Mat (Mat);
               end if;
            end if;
            if B.Made and then not (for some T of Tents =>
              (for some P in 1 .. T.Places =>
                 (T.Rolled (P) or else T.Transfer = Carry_Pitch) and then T.Pallets (P) = I))
            then
               Bed (B.Feet, B.Toward);
            end if;
         end;
      end loop;
      for H in 1 .. House_Count loop
         declare
            V : constant House_View := House_At (H);
            Lake_Hut : constant Boolean := Castle.Views.Is_Fisher_Lot (V.Zone);
            procedure Indoor_Bed (Mark : Vec3) is
               Axis : constant Vec3 := Bed_Axis (H);
               Feet : constant Vec3 := Mark + Axis * Bed_Tuck_M (H);
            begin
               Bed (Feet, Feet + Axis, House => (if V.Walk then 0 else H));
            end Indoor_Bed;
         begin
            --  Only paid fittings belong in a lake workshop.
            if Lake_Hut then
               if Fisheries.Has_Rack (H) then
                  Castle.Hut_Fittings.Put (Fisheries.Layout (H), Rack => True, Fish => Fisheries.On_Hooks (H));
               end if;
            elsif V.Phase = Standing then
               if Castle.Buildings."=" (V.Kind, Castle.Buildings.Storehouse) then
                  Show_Stock (H);
               elsif Castle.Buildings."=" (V.Kind, Castle.Buildings.Hovel) then
                  Show_Hearth (H);
               end if;
               Show_Bench (H);
               Show_Shelf (H, False, V.Owner);
               Show_Shelf (H, True, V.Bunkmate);
               if Has_Table (H) then
                  Show_Furniture (H, Table_Place (H), 1.0);
                  if Has_Stool (H) then
                     Show_Furniture (H, Stool_Place (H), 1.0, Kind => Castle.Equipment.Make_Stool);
                  end if;
               end if;
               if H = Carpenter_House and then Has_Bench (H) and then Doorway_Count (H) > 0 then
                  declare
                     D : constant Doorway_View := Doorway_At (H, 1);
                     Jamb : constant Vec3 := D.Foot - D.Along * 0.25 + (0.0, 0.0, 1.60);
                  begin
                     if Castle.Cutaway.Wall_Cover_At (Jamb.X, Jamb.Y, Jamb.Z) >= 0.5 then
                        Put_In_House (H, Castle.Props.Joiners_Sign, Jamb - D.Inward * 0.125,
                                      Arctan (-D.Inward.X, D.Inward.Y));
                     end if;
                  end;
               end if;
            end if;
            if Castle.Serfs.Building_Tools and then V.Lumber_Camp and then V.Phase in Framing | Walling | Roofing then
               Show_Camp_Materials (H, V);
            elsif Castle.Serfs.Building_Tools and then V.Phase in Ground .. Roofing
              and then not Castle.Buildings."=" (V.Kind, Castle.Buildings.Storehouse) and then not V.Marked
            then
               Show_Site_Materials (H);
            end if;
            --  A fisher has one paid pallet, no family row.
            if Lake_Hut then
               if V.Has_Bed then
                  Indoor_Bed (V.Bed);
               end if;
            else
               for J in V.Middle_Beds'Range loop
                  if V.Middle_Beds (J).Made then
                     Indoor_Bed (Child_Bed_At (H, J));
                  end if;
               end loop;
               if V.Has_Second_Bed then
                  Indoor_Bed (V.Second_Bed);
               end if;
               if V.Has_Bed then
                  Indoor_Bed (V.Bed);
               end if;
            end if;
         end;
      end loop;
      case Delivery.Phase is
         when No_Bundle => null;
         when Packed | Collecting | Lifting_Table =>
            Show_Furniture (Delivery.Source, Delivery.Place, 0.0, Delivery.Hand, Delivery.Progress,
                            Kind => Delivery.Kind, Inverted => True, Rack => Finished_Rack (Delivery.From_Store, Delivery.Kind));
         when Stowing =>
            Show_Furniture (0, Delivery.Place, 0.0, Delivery.Hand, 1.0 - Delivery.Progress,
                            Kind => Delivery.Kind, Inverted => True, Rack => Finished_Rack (Delivery.To_Store, Delivery.Kind));
         when Carrying_Table =>
            Show_Furniture (0, Delivery.Place, 0.0, Delivery.Hand, 1.0, Kind => Delivery.Kind);
         when Setting_Table =>
            declare
               Done : constant Float := Table_Assembly (Delivery);
               P : constant Vec3 := (if Is_Smoker (Delivery)
                                     then Castle.Hut_Fittings.Parcel_Base (Fisheries.Layout (Delivery.Home), Done)
                                     elsif Is_Stool (Delivery)
                                     then Delivery.Place + Bench_Across (Delivery.Home) * Stool_Depth (Done)
                                     else Delivery.Place);
            begin
               Show_Furniture (Delivery.Home, P, Done, Delivery.Hand,
                               Float'Max (0.0, 1.0 - Delivery.Progress / Lowering (Delivery)),
                               Kind => Delivery.Kind);
            end;
      end case;
   end Show_Beds;

   --  The band's cloaks (John, 2026-11-12: "they can set down next to their
   --  bed during the summer, wear it during with their winter clothes in the
   --  winter, and use it as a blanket when they sleep"): asleep, each lies
   --  under its own; awake and not in winter (when it is on its back), it
   --  lies folded by the head of its owner's bed.
   --  Serf S's cloak spread over it as it lies.
   procedure Spread_Cloak (S : Positive) is
      Hips, Along, Belly : Vec3;
      K : constant Float := Castle.Serfs.Height_Of (S) / 1.7;
   begin
      Castle.Serfs.Lying_Frame (S, Hips, Along, Belly);
      Castle.Props.Put_In
        (Castle.Props.Cloak_Spread (Castle.Serfs.Cloak_Of (S)),
         (X => Along * K, Y => (-Along.Y * K, Along.X * K, 0.0), Z => (0.0, 0.0, K), O => Hips + Belly * (0.14 * K)));
   end Spread_Cloak;

   --  The cloaks of cloth.  Worn on its back from the start (its top held
   --  across the shoulders, behind the neck) until its owner has made the
   --  bed it sleeps on; then taken off where it is (let go: it falls), and
   --  over its owner asleep (laid over it from above: it settles over its
   --  body); awake again it is left lying on the bed.  In winter it is worn
   --  whenever its owner is awake, as before.  Snapped onto the shoulders
   --  again after a jump (a load, a fast clock) and whenever it is put on.
   --  From a sleeper's feet toward its head, as its bed lies (back from its
   --  feet, away from what they point to).
   function Toward_Head (P : Castle.Colony.Bed_View) return Vec3 is
      Dx : constant Float := P.Feet.X - P.Toward.X;
      Dy : constant Float := P.Feet.Y - P.Toward.Y;
      L  : constant Float := Sqrt (Dx * Dx + Dy * Dy);
   begin
      return (if L > 0.01 then (Dx / L, Dy / L, 0.0) else (1.0, 0.0, 0.0));
   end Toward_Head;

   Cloth_Near_M : constant := 40.0;   --  a cloak further than this from the eye hangs straight, not stepped

   --  A sleeper as it is dressed, for the cloak laid over it (Cloak_Fit; John, 2026-11-22: "the
   --  cloak clipping through their clothing when they sleep needs a bit of a fix ... just add their
   --  clothes to the "clip box", so the cloak wraps around it when they sleep").  The cloth is kept
   --  out of capsules, and the ten it was kept out of are a body's middle lines with radii of their
   --  own: none lies along the ribs at all, and a sleeve, a skirt or a shoulder is wider than the
   --  one it hangs on.  This is every box of the sleeper's own rig, as its bones lie: a capsule
   --  along the box's longest side, as thick as the box from corner to corner across it; two or
   --  three side by side for one much wider than it is deep (the chest, the hips, a skirt).  So
   --  whatever a look is dressed in is in it, and a box added to a look is in it with nothing
   --  more to do.  What is thinner than a pixel and a half is left out (a braid, a scabbard).
   function Dressed (S : Positive; F : Castle.Poses.Frames; Inside_Up : Boolean) return Castle.Cloth.Capsules is
      R   : constant Castle.Bodies.Rig := Castle.Serfs.Rig_Of (S);
      Px  : constant Float := Castle.Bodies.Px;
      Got : Castle.Cloth.Capsules (1 .. 3 * Castle.Bodies.Max_Boxes);
      N   : Natural := 0;
   begin
      for I in 1 .. R.Count loop
         declare
            B   : Castle.Bodies.Box renames R.Boxes (I);
            Fb  : constant Castle.Poses.Frame := F (B.On);
            Ax  : constant array (1 .. 3) of Vec3 := [Normalize (Fb.X), Normalize (Fb.Y), Normalize (Fb.Z)];
            Sz  : constant array (1 .. 3) of Float := [B.Size.X * Px, B.Size.Y * Px, B.Size.Z * Px];
            Mid : constant Vec3 :=
              Castle.Poses.Place (Fb, (B.Lo.X + 0.5 * B.Size.X, B.Lo.Y + 0.5 * B.Size.Y, B.Lo.Z + 0.5 * B.Size.Z));
            Long : constant Positive :=
              (if Sz (1) >= Sz (2) and then Sz (1) >= Sz (3) then 1 elsif Sz (2) >= Sz (3) then 2 else 3);
            A1  : constant Positive := (if Long = 1 then 2 else 1);          --  the two sides across it,
            A2  : constant Positive := (if Long = 3 then 2 else 3);
            Wide : constant Positive := (if Sz (A1) >= Sz (A2) then A1 else A2);   --  the wider and the thinner
            Thin : constant Positive := (if Wide = A1 then A2 else A1);
         begin
            if Sz (Thin) >= 1.5 * Px then
               declare
                  Lobes : constant Positive :=
                    (if Sz (Wide) > 1.6 * Sz (Thin)
                     then Integer'Min (3, Integer (Float'Ceiling (Sz (Wide) / Sz (Thin)))) else 1);
                  Rad   : constant Float := Sqrt ((0.5 * Sz (Wide) / Float (Lobes)) ** 2 + (0.5 * Sz (Thin)) ** 2);
                  Half  : constant Float := Float'Max (0.0, 0.5 * Sz (Long) - Rad);
                  --  A raised boot toe can fit between two cloth nodes.
                  Padding : constant Float := (if Inside_Up and then B.On in Castle.Bodies.Foot_L | Castle.Bodies.Foot_R
                                               then Px else 0.0);
               begin
                  for K in 1 .. Lobes loop
                     declare
                        C : constant Vec3 :=
                          Mid + Ax (Wide) * (Sz (Wide) * ((Float (K) - 0.5) / Float (Lobes) - 0.5));
                     begin
                        N := N + 1;
                        Got (N) := (A => C - Ax (Long) * Half, B => C + Ax (Long) * Half, R => Rad + Padding);
                     end;
                  end loop;
               end;
            end if;
         end;
      end loop;
      return Got (1 .. N);
   end Dressed;

   procedure Show_Cloths is
      use Castle.Colony;
      use Castle.Cloth;
      Dt  : constant Float := Step_Seconds;
      Eye : constant Vec3 := Castle.Camera.Eye (Cam);
   begin
      for I in 1 .. Members loop
         if Serf_Of (I) > 0 and then not Dead (I) then
            declare
               S  : constant Positive := Serf_Of (I);
               F  : constant Castle.Poses.Frames := Castle.Serfs.Frames_Home (S);   --  (where it stands on the map: drawn through the turn)
               K  : constant Float := Castle.Serfs.Height_Of (S) / 1.7;
               P  : constant Bed_View := Sleeping_Place (I);
               --  (down, and still: laid over a body still lying down it falls beside it, and over one still
               --  easing into its place, as one does into its bed in a hovel when a save is loaded, it is lain on)
               Asleep : constant Boolean :=
                 Doing (I) = Sleeping and then Castle.Serfs.Lies (S) > 0.97
                 and then (Cloak_State (I) = Over or else Cloak_Still (I) >= Still_Frames);
               Want : constant Cloak_Is :=
                 (if Asleep then Over elsif not P.Made or else Season_Winter then Worn else Off);
               --  Turn the personal cloak over only on arrival at
               --  the owner's made indoor pallet. Empty straw, camp
               --  bedding and the worn face stay as they were.
               Inside_Up : constant Boolean := Want = Over and then At_Home (I)
                 and then Castle.Props.Sleeper_Top (P.Made, P.Feet, Where (I)) >= 0.0;
               Sl : constant Vec3 := F (Castle.Bodies.Upper_Arm_L).O;
               Sr : constant Vec3 := F (Castle.Bodies.Upper_Arm_R).O;
               Fw : constant Vec3 := F (Castle.Bodies.Chest).Y;
               Fl : constant Float := Sqrt (Fw.X * Fw.X + Fw.Y * Fw.Y);
               Back : constant Vec3 := (if Fl > 1.0e-3 then (-Fw.X / Fl, -Fw.Y / Fl, 0.0) else (0.0, 0.0, 0.0));
               Top  : Row_Points;
               C    : Cloth_Id renames Cloak_Cloth (I);
               Mount : constant Natural := (if Want = Worn then Mount_Of (I) else 0);
               Riding : constant Boolean := Mount in Horse_Anim'Range and then Horse_Anim (Mount) > 0;
               Near : constant Boolean :=
                 Want /= Worn or else (Sl.X - Eye.X) ** 2 + (Sl.Y - Eye.Y) ** 2 <= Cloth_Near_M ** 2;
               Reset_Folds : Boolean := not Near;
               --  the body, as capsules: the trunk, the hips, the head, the limbs
               Hips : constant Vec3 := F (Castle.Bodies.Pelvis).O - F (Castle.Bodies.Pelvis).Z * (0.08 * K);
               --  and what it carries on its back all day, a gatherer's basket or a porter's sack (boxes of
               --  its chest, Castle.Bodies): the cloak hangs over it, not through it
               Worn_Look : Castle.Bodies.Outfit renames Outfit_Shown (I);
               Packed : constant Boolean := Worn_Look.Job in Castle.Bodies.Gatherer | Castle.Bodies.Porter;
               Up_C   : constant Vec3 := Normalize (F (Castle.Bodies.Chest).Z);
               Side_C : constant Vec3 := Normalize (F (Castle.Bodies.Chest).X);
               --  (how far behind the chest's middle the pack's own middle and its far face are: a basket is
               --  four pixels deep, a sack three, each half a pixel off the back, and a pixel further off over
               --  winter clothes: Castle.Bodies, "Gear on the back")
               Basket   : constant Boolean := Castle.Bodies."=" (Worn_Look.Job, Castle.Bodies.Gatherer);
               Pack_Mid : constant Float :=
                 (if Basket then 0.225 else 0.20) + (if Worn_Look.Winter then 0.05 else 0.0);
               Pack_Far : constant Float :=
                 (if Basket then 0.325 else 0.275) + (if Worn_Look.Winter then 0.05 else 0.0);
               Pack   : constant Vec3 :=
                 (if Packed
                  then (Sl + Sr) * 0.5 - Up_C * (0.13 * K) - Normalize (F (Castle.Bodies.Chest).Y) * (Pack_Mid * K)
                  else F (Castle.Bodies.Chest).O);
               Caps : constant Capsules :=
                 [(F (Castle.Bodies.Chest).O, F (Castle.Bodies.Pelvis).O, 0.15 * K),
                  (Pack - Side_C * (if Packed then 0.06 * K else 0.0), Pack + Side_C * (if Packed then 0.06 * K else 0.0),
                   (if Packed then 0.14 * K else 0.0)),    --  (its far edges are 0.16 from its middle)
                  (Hips, Hips, 0.15 * K),
                  (F (Castle.Bodies.Head).O + F (Castle.Bodies.Head).Z * (0.1 * K),
                   F (Castle.Bodies.Head).O + F (Castle.Bodies.Head).Z * (0.1 * K), 0.11 * K),
                  (F (Castle.Bodies.Thigh_L).O, F (Castle.Bodies.Shin_L).O, 0.08 * K),
                  (F (Castle.Bodies.Thigh_R).O, F (Castle.Bodies.Shin_R).O, 0.08 * K),
                  (F (Castle.Bodies.Shin_L).O, F (Castle.Bodies.Foot_L).O, 0.06 * K),
                  (F (Castle.Bodies.Shin_R).O, F (Castle.Bodies.Foot_R).O, 0.06 * K),
                  (F (Castle.Bodies.Upper_Arm_L).O, F (Castle.Bodies.Forearm_L).O, 0.055 * K),
                  (F (Castle.Bodies.Upper_Arm_R).O, F (Castle.Bodies.Forearm_R).O, 0.055 * K)];
               --  the ground it falls to: under its wearer, or under the middle of it (on a bed: the bed's top)
               Bed_Ah : constant Vec3 := Toward_Head (P);
               Bed_C  : constant Vec3 := P.Feet + Bed_Ah * (1.05 - P.Tuck_M);
               Mid_P  : constant Vec3 := (if C > 0 and then Cloak_State (I) /= Not_Yet then Point (C, 3, 4) else Bed_C);
               Ground : constant Float :=
                 (if Want = Worn then Castle.Serfs.Where (S).Z
                  elsif P.Made and then (Mid_P.X - Bed_C.X) ** 2 + (Mid_P.Y - Bed_C.Y) ** 2 < 1.21
                  then P.Feet.Z + Castle.Props.Pallet_Height_M
                  else Castle.Serfs.Ground_At (Mid_P.X, Mid_P.Y, Mid_P.Z));
               --  laid flat on its bed, from the head end down
               procedure On_Bed is
                  Ac : constant Vec3 := (-Bed_Ah.Y, Bed_Ah.X, 0.0);
               begin
                  Lay (C, Bed_C + (0.0, 0.0, 0.15) + Bed_Ah * (0.5 * K) - Ac * (0.4 * K), Ac * (0.8 * K), Bed_Ah * (-1.0 * K));
               end On_Bed;
               --  laid flat over where it sleeps, a little above, from the head end down toward its feet
               procedure Over_Sleeper is
                  Head : constant Vec3 := F (Castle.Bodies.Head).O;
                  Mid  : constant Vec3 := Hips + (Head - Hips) * 0.3;
                  Dx   : constant Float := Hips.X - Head.X;
                  Dy   : constant Float := Hips.Y - Head.Y;
                  Dl   : constant Float := Float'Max (1.0e-3, Sqrt (Dx * Dx + Dy * Dy));
                  Dn   : constant Vec3 := (Dx / Dl, Dy / Dl, 0.0);
                  Ac   : constant Vec3 := (-Dn.Y, Dn.X, 0.0);
               begin
                  --  (over all it is dressed in: a little higher, clear of the shoulder that is uppermost)
                  Lay (C, Mid + (0.0, 0.0, (if Cloak_Fit then 0.6 else 0.45) * K) - Dn * (0.4 * K) - Ac * (0.4 * K),
                       Ac * (0.8 * K), Dn * (1.0 * K));
               end Over_Sleeper;
            begin
               for T in 1 .. Nu loop
                  declare
                     U : constant Float := Float (T - 1) / Float (Nu - 1);
                  begin
                     --  (over a pack it is thrown round the pack's far edge, by the chest's own back and
                     --  up: the pack leans with its bearer)
                     Top (T) :=
                       (if Packed
                        then Sl + (Sr - Sl) * U
                             - Normalize (F (Castle.Bodies.Chest).Y)
                               * ((0.07 + (Pack_Far - 0.04) * Sin (Ada.Numerics.Pi * U)) * K)
                             + Up_C * (0.04 * K)
                        else Sl + (Sr - Sl) * U
                             + Back * ((0.07 + 0.06 * Sin (Ada.Numerics.Pi * U)) * K) + (0.0, 0.0, 0.03 * K));
                  end;
               end loop;
               if C = 0 then
                  C := New_Cloth (0.8 * K, 1.0 * K);
                  Cloak_State (I) := Not_Yet;
               end if;
               if C > 0 then
                  if Want /= Cloak_State (I) then
                     case Want is
                        when Worn =>
                           Reset_Folds := True;
                           Hang (C, Top, (0.0, 0.0, -1.0));
                        when Over =>
                           Over_Sleeper;
                           Cloak_Laid (I) := Hips;
                        when Off =>
                           if Cloak_State (I) = Not_Yet then
                              On_Bed;                          --  (first seen off: on its bed)
                           else
                              Unpin (C);                       --  taken off, or left as it rises: it falls
                              Wake (C);
                           end if;
                        when Not_Yet =>
                           null;
                     end case;
                     Cloak_State (I) := Want;
                  elsif Want = Over and then Cloak_Still (I) >= Still_Frames
                    and then Sqrt ((Hips.X - Cloak_Laid (I).X) ** 2 + (Hips.Y - Cloak_Laid (I).Y) ** 2) > 0.2
                  then
                     Over_Sleeper;                             --  (its sleeper has moved from under it: laid again)
                     Cloak_Laid (I) := Hips;
                  elsif Want = Worn then
                     if Sqrt ((Top (3).X - Cloak_Pin (I).X) ** 2 + (Top (3).Y - Cloak_Pin (I).Y) ** 2) > 0.8
                       or else not Near
                     then
                        Reset_Folds := True;
                        Hang (C, Top, (0.0, 0.0, -1.0));       --  (a jump: put on again; far off: hung straight)
                     else
                        Pin (C, Top);
                     end if;
                  end if;
                  Cloak_Pin (I) := Top (3);
                  if Dt > 0.0 then
                     Cloak_Still (I) :=
                       (if Sqrt ((Hips.X - Cloak_Hips (I).X) ** 2 + (Hips.Y - Cloak_Hips (I).Y) ** 2
                                 + (Hips.Z - Cloak_Hips (I).Z) ** 2) < 0.1 * Dt
                        then Natural'Min (Cloak_Still (I) + 1, Still_Frames) else 0);
                  end if;
                  Cloak_Hips (I) := Hips;
                  if Near and then not (Riding and then Reset_Folds) then
                     Step (C, Dt, (if Want = Off then Capsules'(1 .. 0 => (A => (0.0, 0.0, 0.0), B => (0.0, 0.0, 0.0), R => 0.0))
                                   elsif Want = Over and then Cloak_Fit then Dressed (S, F, Inside_Up)
                                   else Caps), Ground, Stick => Want = Over);
                  end if;
                  if Riding then
                     declare
                        Hip : constant Castle.Poses.Frame :=
                          Castle.Animals.Frames_Of (Horse_Anim (Mount)) (Castle.Bodies.Pelvis);
                     begin
                        Drape (C, Castle.Riding.Folds (Top, Castle.Riding.Saddle (Hip), K, Dismount (I)),
                               Slack => (if Reset_Folds then 0.0 else 0.019));
                     end;
                  end if;
                  declare        --  (lying or worn in a house drawn turned: drawn through its turn)
                     Mid : constant Vec3 := Point (C, 3, 4);
                     Kh  : constant Natural := Castle.Colony.House_On (Mid.X, Mid.Y);
                  begin
                     if Cloak_State (I) = Worn and then I in Turned_In'Range and then Turned_In (I) > 0 then
                        --  (on a back: through as much of the turn as its wearer is, wherever about the house
                        --  that is; by where the cloth lay, a builder's outside the walls was drawn apart from it)
                        Castle.Props.Put_Cloth (C, Castle.Serfs.Cloak_Of (S), House_Turns (Turned_In (I)).Pivot,
                                                House_Turns (Turned_In (I)).Radians * Turned_Part (I));
                     elsif Kh in House_Turns'Range and then House_Turns (Kh).Radians /= 0.0 and then House_Turns (Kh).People then
                        Castle.Props.Put_Cloth (C, Castle.Serfs.Cloak_Of (S), House_Turns (Kh).Pivot, House_Turns (Kh).Radians,
                                                Inside_Up => Inside_Up);
                     else
                        Castle.Props.Put_Cloth (C, Castle.Serfs.Cloak_Of (S), Inside_Up => Inside_Up);
                     end if;
                  end;
               end if;
            end;
         end if;
      end loop;
   end Show_Cloths;

   --  Roofs cleared on the camera's ray (Castle.Cutaway): every house with
   --  thatch on it, by its walls' corners and its ridge; drawn time, so a
   --  recording repeats.
   Point_Has : Boolean := False;                --  the pointer's ray landed on something a frame ago,
   Point_To  : Vec3 := (0.0, 0.0, 0.0);         --  there (and a little on); kept while the pointer is on the interface

   procedure Follow_Roofs is
      use Castle.Colony;
      pragma Compile_Time_Error (Castle.Cutaway.Max_Roofs < Max_Houses + 2 + Tent_List'Length,
                                 "The cutaway must also cover both stables and all tents");
      Roofs : Castle.Cutaway.Roof_List (1 .. House_Count + 2 + Tents'Length);
      N     : Natural := 0;
      S     : constant Shelter_View := Stable_Shelter;
   begin
      for K in 1 .. House_Count loop
         declare
            V : constant House_View := House_At (K);
         begin
            --  (a storehouse's yard is laid after its roof: it is roofed then too.  Left out, a
            --  storehouse whose yard was never finished never opened: John, 2026-11-17,
            --  "Storehouse needs the transparency the same as the habitations")
            if V.Phase in Roofing | Trimming | Yard | Standing then
               N := N + 1;
               --  (one drawn turned: by its turn, as the game draws it)
               Roofs (N) := Castle.Cutaway.Of_Corners
                 (K, V.Corner (1), V.Corner (2), V.Corner (3), V.Corner (4), V.Top_Z,
                  Pivot   => (if K in House_Turns'Range then House_Turns (K).Pivot else (0.0, 0.0, 0.0)),
                  Radians => (if K in House_Turns'Range then House_Turns (K).Radians else 0.0));
            end if;
         end;
      end loop;
      --  (the stable's building as a house: its number one past every house's)
      if S.Has then
         N := N + 1;
         Roofs (N) := Castle.Cutaway.Of_Corners (Max_Houses + 1, S.Corner (1), S.Corner (2), S.Corner (3), S.Corner (4),
                                                 S.Top_Z, Pivot => S.Pivot, Radians => S.Turn);
      end if;
      if Other_Stable > 0 then               --  (the other's, where two stand: one past the stable's)
         declare
            S2 : constant Shelter_View := Stable_Shelter (Other_Stable);
         begin
            if S2.Has then
               N := N + 1;
               Roofs (N) := Castle.Cutaway.Of_Corners (Max_Houses + 2, S2.Corner (1), S2.Corner (2), S2.Corner (3),
                                                       S2.Corner (4), S2.Top_Z, Pivot => S2.Pivot, Radians => S2.Turn);
            end if;
         end;
      end if;
      Tents := Camp_Tents;
      for K in Tents'Range loop
         declare
            T : Tent_View renames Tents (K);
            X : constant Vec3 := T.Outward * (Tent_Depth * 0.5);
            Y : constant Vec3 := T.Across * (Float (T.Places) * Tent_Spacing * 0.5);
         begin
            if T.Pitched and then (T.Bedded > 0 or else Pitch_By_Hand) then
               N := N + 1;
               Roofs (N) := Castle.Cutaway.Of_Corners
                 (Max_Houses + 2 + K, T.Centre - X - Y, T.Centre + X - Y, T.Centre + X + Y, T.Centre - X + Y,
                  T.Centre.Z + (if K = 7 then Castle.Props.Pennon_Top_M else Castle.Props.Tent_Ridge_M));
            end if;
         end;
      end loop;
      Castle.Cutaway.Follow (Castle.Camera.Eye (Cam), Castle.Camera.Target (Cam), Roofs (1 .. N), Step_Seconds,
                             Pointing => Point_Has, Pointed => Point_To);
   end Follow_Roofs;

   procedure Show_Cloaks is
      use Castle.Colony;
   begin
      if Cloth_On then
         Show_Cloths;
         return;
      end if;
      for I in 1 .. Members loop
         if Serf_Of (I) > 0 and then not Dead (I) then
            declare
               S   : constant Positive := Serf_Of (I);
               Col : constant Castle.Bodies.RGB := Castle.Serfs.Cloak_Of (S);
            begin
               if Doing (I) = Sleeping and then Castle.Serfs.Lies (S) > 0.6 then
                  Spread_Cloak (S);
               elsif not Season_Winter then
                  declare
                     P  : constant Bed_View := Sleeping_Place (I);
                     Dx : constant Float := P.Toward.X - P.Feet.X;
                     Dy : constant Float := P.Toward.Y - P.Feet.Y;
                     L  : constant Float := Sqrt (Dx * Dx + Dy * Dy);
                     Sd : constant Float := (if I mod 2 = 0 then 0.62 else -0.62);
                     Back : constant Float := 1.5 - P.Tuck_M;
                  begin
                     if L > 0.01 then
                        Castle.Props.Put (Castle.Props.Cloak_Folded (Col),
                                          (P.Feet.X - Back * Dx / L - Sd * Dy / L, P.Feet.Y - Back * Dy / L + Sd * Dx / L,
                                           P.Feet.Z),
                                          Arctan (Dy, Dx) + 0.35 * Sd);
                     end if;
                  end;
               end if;
            end;
         end if;
      end loop;
   end Show_Cloaks;

   procedure Show_Member_Routes is
      use Castle.Colony;
      Lift : constant Vec3 := (0.0, 0.0, 0.08);
      Palette_C : constant array (0 .. 5) of Castle.Marks.Colour :=
        [(1.0, 0.85, 0.3, 0.75), (0.45, 0.85, 1.0, 0.75), (0.75, 1.0, 0.45, 0.75),
         (1.0, 0.6, 0.85, 0.75), (1.0, 1.0, 1.0, 0.7), (0.7, 0.6, 1.0, 0.75)];
   begin
      for I in 1 .. Members loop
         declare
            R : constant Route_View := Route_Of (I);
            L : constant Positive := Leg_Of (I);
            C : constant Castle.Marks.Colour := Palette_C (I mod Palette_C'Length);
            W : constant Vec3 := Where (I);
         begin
            if Doing (I) = Walking and then R.N >= 2 and then L < R.N then
               Castle.Marks.Strip ((W.X, W.Y, R.Pts (L).P.Z) + Lift,
                                   (R.Pts (L + 1).P.X, R.Pts (L + 1).P.Y, R.Pts (L).P.Z) + Lift, 0.12, C);
               for K in L + 1 .. R.N - 1 loop
                  Castle.Marks.Strip (R.Pts (K).P + Lift, (R.Pts (K + 1).P.X, R.Pts (K + 1).P.Y, R.Pts (K).P.Z) + Lift,
                                      0.12, C);
               end loop;
            end if;
         end;
      end loop;
   end Show_Member_Routes;

   --  Keep the quick row and refusal preview while the pointer moves.
   --  The full survey tries the next seeded design on every street.
   Survey_Line : Castle.Colony.Pull_View;
   type Street_Sides is array (Boolean) of Boolean;
   Survey_Sides : Street_Sides := [others => False];
   Survey_Rows : Natural := 0;
   Survey_Age : Float := 0.0;
   Survey_Visible : Boolean := False;
   Survey_Zones, Survey_Paths, Survey_Houses : Natural := 0;

   procedure Show_Street (Line : Castle.Colony.Pull_View; Sides : Street_Sides; Held : Boolean) is
      use Castle.Colony;
   begin
      Survey_Visible := True;
      if not Held or else Survey_Line /= Line or else Survey_Rows /= Tools.Rows or else Survey_Sides /= Sides then
         Survey_Line := Line;
         Survey_Sides := Sides;
         Survey_Rows := Tools.Rows;
         Survey_Age := 0.0;
         Tools.Preview_Homes.Ready := False;
      else
         Survey_Age := Survey_Age + (if Record_N > 0 or else Frames > 0 then 1.0 / 30.0 else Frame_Seconds);
      end if;
      if Survey_Age >= 0.18
        and then (not Tools.Preview_Homes.Ready or else Survey_Zones /= Zones_Version
                  or else Survey_Paths /= Path_Count or else Survey_Houses /= House_Count
                  or else Tools.Preview_Homes.Prior /= Lot_Count
                  or else Tools.Preview_Homes.Outlook.Waiting /= Homes_Needed)
      then
         Tools.Preview_Homes := Survey_Housing (Line, Pull_Rows'Val (Tools.Rows mod 3));
         Survey_Zones := Zones_Version;
         Survey_Paths := Path_Count;
         Survey_Houses := House_Count;
      end if;
      if Tools.Preview_Homes.Ready then
         Castle.Zone_Marks.Show_Survey (Tools.Preview_Homes);
      end if;
   end Show_Street;

   --  What a click will do in the colony tools: the path from its last point
   --  to the cursor, the stockpile from its first corner, the stake's spot.
   procedure Show_Tool_Preview is
      Held : constant Boolean := Survey_Visible;
      P : Vec3;
      Lay  : constant Castle.Marks.Colour := (0.95, 0.85, 0.5, 0.55);
      Zone : constant Castle.Marks.Colour := (0.95, 0.85, 0.55, 0.6);
   begin
      --  (why what is held is refused: said only while it is held over ground that refuses it, so
      --  the last reason does not stay by the cursor once it is off the ground or over a panel)
      Tools.Warn := Castle.Text.To_Line ("");
      Survey_Visible := False;
      Tools.Preview_Bays := 0;
      Tools.Extending := False;
      if Tools.Mode = Castle.HUD.Edit or else not Cursor_Hit.Found or else Castle.UI.Wants_Mouse
        or else Castle.HUD.Menu_Open
      then
         return;
      end if;
      P := Ground_Point (Cursor_Hit) + (0.0, 0.0, 0.06);
      case Tools.Mode is
         when Castle.HUD.Stake =>
            if Castle.Actions.Square_Stake and then not Castle.Colony.Has_Stake then
               --  (the square the colony is founded on, held: its floor and the path round it)
               declare
                  Plan : constant Castle.Colony.Square_Plan :=
                    Castle.Colony.Plan_Square (Ground_Point (Cursor_Hit), Tools.Way);
                  C    : constant Castle.Marks.Colour := (if Plan.Ok then Lay else Castle.Zone_Marks.Refused_C);
                  function At_Z (V : Vec3) return Vec3 is ((V.X, V.Y, Plan.Middle.Z));
               begin
                  if Plan.Ok then
                     Castle.Zone_Marks.Show_Plan (Castle.Zone_Marks.Planned);
                     Tools.Warn := Castle.Text.To_Line ("");
                  else
                     Castle.Zone_Marks.Show_Lot (Plan.Corner, P.Z, Castle.Zone_Marks.Refused_C);
                     Tools.Warn := Castle.Text.To_Line (Castle.Colony.Square_Refusal);
                  end if;
                  for K in 1 .. 4 loop
                     Castle.Zone_Marks.Show_Path_Line (At_Z (Plan.Ring (K)), At_Z (Plan.Ring (K mod 4 + 1)), C);
                  end loop;
               end;
            end if;
            Castle.Marks.Strip (P + (-0.4, 0.0, 0.0), P + (0.4, 0.0, 0.0), 0.1, Zone);
            Castle.Marks.Strip (P + (0.0, -0.4, 0.0), P + (0.0, 0.4, 0.0), 0.1, Zone);
         when Castle.HUD.Path =>
            if Tools.Path_Started then
               --  (the line as it will be laid: straight or at 45 degrees; and what of it will not
               --  be laid, in the colour of a thing refused, with why by the pointer)
               --  And stopped where a path cannot be laid (Castle.Actions.Path_Cut): a bar across it
               --  there, the rest out to where it is pointed in the refused colour, and why.
               declare
                  use type Castle.Colony.Path_Stop;
                  Pull : constant Castle.Colony.Line_Reach :=
                    Castle.Actions.Path_Pulled (Tools.Path_From, Ground_Point (Cursor_Hit));
                  To   : Vec3 renames Pull.To;
                  Dx   : constant Float := Pull.Asked.X - Tools.Path_From.X;
                  Dy   : constant Float := Pull.Asked.Y - Tools.Path_From.Y;
                  Len  : constant Float := Float'Max (0.01, Sqrt (Dx * Dx + Dy * Dy));
                  Bar  : constant Vec3 := (To.X, To.Y, Float'Max (To.Z, Castle.Nav.Surface_Z (To.X, To.Y)) + 0.12);
               begin
                  Castle.Zone_Marks.Show_Path_Line (Tools.Path_From, To, Lay);
                  if Castle.Actions.Path_Marks then
                     Castle.Zone_Marks.Show_Path_Stops (Tools.Path_From, To);
                     if Pull.Stop /= Castle.Colony.Not_Stopped
                       and then (abs (To.X - Pull.Asked.X) > 0.01 or else abs (To.Y - Pull.Asked.Y) > 0.01)
                     then
                        Castle.Zone_Marks.Show_Path_Stops (To, Pull.Asked, Whole => True);
                        Castle.Marks.Strip (Bar + (-Dy / Len, Dx / Len, 0.0), Bar + (Dy / Len, -Dx / Len, 0.0), 0.3,
                                            (0.98, 0.95, 0.85, 0.95));
                        Tools.Warn := Castle.Text.To_Line
                          (if abs (To.X - Tools.Path_From.X) < 0.01 and then abs (To.Y - Tools.Path_From.Y) < 0.01
                           then "no path from here: " & Castle.Colony.Path_Stop_Words (Pull.Stop, None_Laid => True)
                           else Castle.Actions.Path_Stopped_Said (Pull));
                     else
                        Tools.Warn := Castle.Text.To_Line (Castle.Actions.Path_Said (Tools.Path_From, To));
                     end if;
                  end if;
               end;
            else
               P := Castle.Actions.Path_Begin (Ground_Point (Cursor_Hit)) + (0.0, 0.0, 0.06);
               Castle.Marks.Strip (P + (-0.5, 0.0, 0.0), P + (0.5, 0.0, 0.0), 0.1, Lay);
            end if;
         when Castle.HUD.Road =>
            --  (a road: its two lanes as they will be laid, each shown as the path tool's line is; cut
            --  where either cannot be laid, a bar across it there and why by the pointer)
            if Tools.Path_Started then
               declare
                  use type Castle.Colony.Path_Stop;
                  Pull : constant Castle.Colony.Line_Reach :=
                    Castle.Actions.Road_Pulled (Tools.Path_From, Ground_Point (Cursor_Hit));
                  To   : Vec3 renames Pull.To;
                  Dx   : constant Float := Pull.Asked.X - Tools.Path_From.X;
                  Dy   : constant Float := Pull.Asked.Y - Tools.Path_From.Y;
                  Len  : constant Float := Float'Max (0.01, Sqrt (Dx * Dx + Dy * Dy));
                  Bar  : constant Vec3 := (To.X, To.Y, Float'Max (To.Z, Castle.Nav.Surface_Z (To.X, To.Y)) + 0.12);
                  A0, A1, B0, B1 : Vec3;
                  Ok   : Boolean;
               begin
                  Castle.Colony.Road_Lanes (Tools.Path_From, To, Ground_Point (Cursor_Hit), A0, A1, B0, B1, Ok);
                  if Ok then
                     Castle.Zone_Marks.Show_Path_Line (A0, A1, Lay);
                     Castle.Zone_Marks.Show_Path_Line (B0, B1, Lay);
                  else
                     Castle.Zone_Marks.Show_Path_Line (Tools.Path_From, To, Lay);
                  end if;
                  if Castle.Actions.Path_Marks then
                     if Ok then
                        Castle.Zone_Marks.Show_Path_Stops (A0, A1);
                        Castle.Zone_Marks.Show_Path_Stops (B0, B1);
                     end if;
                     if Pull.Stop /= Castle.Colony.Not_Stopped
                       and then (abs (To.X - Pull.Asked.X) > 0.01 or else abs (To.Y - Pull.Asked.Y) > 0.01)
                     then
                        Castle.Marks.Strip (Bar + (-1.5 * Dy / Len, 1.5 * Dx / Len, 0.0), Bar + (1.5 * Dy / Len, -1.5 * Dx / Len, 0.0),
                                            0.3, (0.98, 0.95, 0.85, 0.95));
                        Tools.Warn := Castle.Text.To_Line
                          (if abs (To.X - Tools.Path_From.X) < 0.01 and then abs (To.Y - Tools.Path_From.Y) < 0.01
                           then "no road from here: " & Castle.Colony.Path_Stop_Words (Pull.Stop, None_Laid => True)
                           else "the road stops here: " & Castle.Colony.Path_Stop_Words (Pull.Stop, None_Laid => False));
                     else
                        Tools.Warn := Castle.Text.To_Line
                          (Castle.Actions.Road_Said (Tools.Path_From, To, Ground_Point (Cursor_Hit)));
                     end if;
                  end if;
               end;
            else
               P := Castle.Actions.Road_Begin (Ground_Point (Cursor_Hit)) + (0.0, 0.0, 0.06);
               Castle.Marks.Strip (P + (-1.0, 0.0, 0.0), P + (1.0, 0.0, 0.0), 0.1, Lay);
            end if;
         when Castle.HUD.Stockpile =>
            --  the lot as it would be taken: turned to its path, drawn out to
            --  it, filled as far as it would fill (or, refused, its outline)
            if Castle.Colony.Box_Place then                 --  (put down whole: the box held, and its path)
               declare
                  Plan : constant Castle.Colony.Box_Plan :=
                    Castle.Colony.Plan_Box (Castle.Colony.Stockpile_Box, Ground_Point (Cursor_Hit), Tools.Way);
               begin
                  if Plan.Lot.Ok then
                     Castle.Zone_Marks.Show_Plan (Castle.Zone_Marks.Planned);
                     Castle.Zone_Marks.Show_Path_Line (Plan.Where.From, Plan.Where.To, Lay);
                     for K in 1 .. Plan.Ring_N loop          --  (its pathway round its other three sides: Set_Pile_Ring)
                        Castle.Zone_Marks.Show_Path_Line (Plan.Ring (K).A, Plan.Ring (K).B, Lay);
                     end loop;
                     Tools.Warn := Castle.Text.To_Line ("");
                  else
                     Castle.Zone_Marks.Show_Lot (Plan.Where.Corner, P.Z, Castle.Zone_Marks.Refused_C);
                     if Plan.Where.Ok then
                        Castle.Zone_Marks.Show_Path_Line (Plan.Where.From, Plan.Where.To, Castle.Zone_Marks.Refused_C);
                     end if;
                     Tools.Warn := Castle.Text.To_Line (Castle.Colony.Box_Refusal);
                  end if;
               end;
            elsif Castle.Colony.One_Stockpile then          --  (the square placed with one click)
               declare
                  Plan : constant Castle.Colony.Lot_Plan := Castle.Colony.Plan_Stockpile_At (P.X, P.Y);
               begin
                  if Plan.Ok then
                     Castle.Zone_Marks.Show_Plan (Castle.Zone_Marks.Planned);
                  else
                     Castle.Zone_Marks.Show_Lot (Plan.Corner, P.Z, Castle.Zone_Marks.Refused_C);
                  end if;
               end;
            elsif Tools.Zone_Started then
               declare
                  Plan : constant Castle.Colony.Lot_Plan :=
                    Castle.Colony.Plan_Stockpile (Tools.Zone_From.X, Tools.Zone_From.Y, P.X, P.Y);
               begin
                  if Plan.Ok then
                     Castle.Zone_Marks.Show_Plan (Castle.Zone_Marks.Planned);
                  else
                     Castle.Zone_Marks.Show_Lot (Plan.Corner, P.Z, Castle.Zone_Marks.Refused_C);
                  end if;
               end;
            else
               Castle.Marks.Strip (P + (-0.5, 0.0, 0.0), P + (0.5, 0.0, 0.0), 0.1, Zone);
               Castle.Marks.Strip (P + (0.0, -0.5, 0.0), P + (0.0, 0.5, 0.0), 0.1, Zone);
            end if;
         when Castle.HUD.Housing =>
            --  the ground it would take, as a stockpile's is shown
            if Tools.Zone_Started and then Castle.Actions.Housing_Pull then
               --  (pulled with its path: its line as the path tool shows one, and each row asked)
               declare
                  To_P : constant Vec3 := Ground_Point (Cursor_Hit);
                  Line : constant Castle.Colony.Pull_View := Castle.Colony.Pull_Line (Tools.Zone_From, To_P);
                  Sides : Street_Sides := [others => False];
                  Why  : Castle.Text.Line := Castle.Text.To_Line ("");
               begin
                  if Line.Ok then
                     for Begun_Side in reverse Boolean loop
                        if (if Begun_Side then Tools.Rows mod 3 /= 1 else Tools.Rows mod 3 /= 0) then
                           declare
                              Plan : constant Castle.Colony.Lot_Plan :=
                                Castle.Colony.Plan_Housing_Pull (Line, Begun_Side, Count => False);
                           begin
                              if Plan.Ok then
                                 Castle.Zone_Marks.Show_Plan (Castle.Zone_Marks.Planned);
                                 Sides (Begun_Side) := True;
                              else
                                 Castle.Zone_Marks.Show_Lot (Plan.Corner, P.Z, Castle.Zone_Marks.Refused_C);
                                 if Castle.Text.Str (Why) = "" then
                                    Why := Castle.Text.To_Line (Castle.Colony.Pull_Refusal);
                                 end if;
                              end if;
                           end;
                        end if;
                     end loop;
                     if Sides (True) or else Sides (False) then
                        Castle.Zone_Marks.Show_Path_Line (Line.From, Line.To, Lay);
                        Show_Street (Line, Sides, Held);
                     else
                        Castle.Zone_Marks.Show_Path_Line (Line.From, Line.To, Castle.Zone_Marks.Refused_C);
                        Tools.Preview_Homes.Ready := False;
                        Tools.Warn := Why;
                     end if;
                  else
                     Tools.Preview_Homes.Ready := False;
                     Castle.Marks.Strip (P + (-0.5, 0.0, 0.0), P + (0.5, 0.0, 0.0), 0.1, Zone);
                     Castle.Marks.Strip (P + (0.0, -0.5, 0.0), P + (0.0, 0.5, 0.0), 0.1, Zone);
                  end if;
               end;
            elsif Tools.Zone_Started then
               declare
                  Plan : constant Castle.Colony.Lot_Plan :=
                    Castle.Colony.Plan_Housing (Tools.Zone_From.X, Tools.Zone_From.Y, P.X, P.Y, Count => False);
               begin
                  if Plan.Ok then
                     Castle.Zone_Marks.Show_Plan (Castle.Zone_Marks.Planned);
                  else
                     Castle.Zone_Marks.Show_Lot (Plan.Corner, P.Z, Castle.Zone_Marks.Refused_C);
                  end if;
               end;
            else
               Castle.Marks.Strip (P + (-0.5, 0.0, 0.0), P + (0.5, 0.0, 0.0), 0.1, Zone);
               Castle.Marks.Strip (P + (0.0, -0.5, 0.0), P + (0.0, 0.5, 0.0), 0.1, Zone);
            end if;
         when Castle.HUD.Look =>
            null;
         when Castle.HUD.Unzone | Castle.HUD.Remove =>
            --  the box it would take housing out of
            if Tools.Zone_Started then
               Castle.Zone_Marks.Show_Lot
                 ([(Tools.Zone_From.X, Tools.Zone_From.Y, P.Z), (P.X, Tools.Zone_From.Y, P.Z), (P.X, P.Y, P.Z),
                   (Tools.Zone_From.X, P.Y, P.Z)], P.Z, Castle.Zone_Marks.Refused_C);
            elsif Tools.Mode = Castle.HUD.Remove then
               --  (what a click of the Remove tool would mark, edged as a thing that is to go: a hovel's
               --  lot, else a stockpile, else the path that would be taken away; housing is taken out by
               --  its two corners, shown once begun)
               declare
                  use Castle.Colony;
                  G : constant Vec3 := Ground_Point (Cursor_Hit);
                  H : constant Natural := Hovel_At (G.X, G.Y);
                  Z : constant Natural := Zone_On (G.X, G.Y);
               begin
                  if H > 0 then
                     Castle.Zone_Marks.Show_Lot (House_At (H).Drawn, House_At (H).Corner (1).Z + 0.05,
                                                 Castle.Zone_Marks.Refused_C, 0.12);
                  elsif Z > 0 and then Zone_At (Z).Kind = Stockpile_Zone and then not Zone_At (Z).Yard then
                     Castle.Zone_Marks.Show_Zone (Z, Castle.Zone_Marks.To_Go);
                  elsif Z = 0 and then On_Path (G.X, G.Y) then
                     Castle.Zone_Marks.Show_Path_Removal (G.X, G.Y);   --  (nothing, where a zone lies along it)
                  end if;
               end;
            end if;
         when Castle.HUD.Stockyard =>
            --  the lot it would take: square to the grid, its side by the path drawn out to it
            if Castle.Colony.Yard_Box then                  --  (put down whole: the box held, and its path)
               declare
                  Plan : constant Castle.Colony.Box_Plan :=
                    Castle.Colony.Plan_Box (Castle.Colony.Stockyard_Box, Ground_Point (Cursor_Hit), Tools.Way);
               begin
                  if Plan.Lot.Ok then
                     Castle.Zone_Marks.Show_Plan (Castle.Zone_Marks.Planned);
                     Castle.Zone_Marks.Show_Path_Line (Plan.Where.From, Plan.Where.To, Lay);
                     Tools.Warn := Castle.Text.To_Line ("");
                  else
                     Castle.Zone_Marks.Show_Lot (Plan.Where.Corner, P.Z, Castle.Zone_Marks.Refused_C);
                     if Plan.Where.Ok then
                        Castle.Zone_Marks.Show_Path_Line (Plan.Where.From, Plan.Where.To, Castle.Zone_Marks.Refused_C);
                     end if;
                     Tools.Warn := Castle.Text.To_Line (Castle.Colony.Box_Refusal);
                  end if;
               end;
            elsif Tools.Zone_Started then
               declare
                  Plan : constant Castle.Colony.Lot_Plan :=
                    Castle.Colony.Plan_Stockyard (Tools.Zone_From.X, Tools.Zone_From.Y, P.X, P.Y);
               begin
                  if Plan.Ok then
                     Castle.Zone_Marks.Show_Plan (Castle.Zone_Marks.Planned);
                  else
                     Castle.Zone_Marks.Show_Lot (Plan.Corner, P.Z, Castle.Zone_Marks.Refused_C);
                  end if;
               end;
            else
               Castle.Marks.Strip (P + (-0.5, 0.0, 0.0), P + (0.5, 0.0, 0.0), 0.1, Zone);
               Castle.Marks.Strip (P + (0.0, -0.5, 0.0), P + (0.0, 0.5, 0.0), 0.1, Zone);
            end if;
         when Castle.HUD.Fisher_Hut =>
            declare
               package F renames Castle.Colony.Fisheries;
               S : constant F.Shore.Site := F.Preview (P.X, P.Y, Tools.Way);
               Warning : constant String := F.Refusal;
               C : constant Castle.Marks.Colour :=
                 (if Warning = "" then Zone else Castle.Zone_Marks.Refused_C);
               U : constant Vec3 := S.U * (0.5 * F.Shore.Lot_M);
               V : constant Vec3 := S.V * (0.5 * F.Shore.Lot_M);
               Mid : constant Vec3 := (S.Centre.X, S.Centre.Y, P.Z);
               Door : constant Vec3 := Mid - V;
            begin
               Tools.Warn := Castle.Text.To_Line (Warning);
               if Dot (U, U) > 0.0 then
                  Castle.Zone_Marks.Show_Lot ([Mid - U - V, Mid + U - V, Mid + U + V, Mid - U + V],
                                              P.Z, C, Follow_Ground => True);
                  --  The short crossbar is the doorway. Point from it
                  --  toward the cast even on a refused orientation.
                  Castle.Marks.Strip (Door - S.U * 0.5, Door + S.U * 0.5, 0.22, C, Of_Ground => True);
                  Castle.Marks.Strip (Door, Door - S.V, 0.13, C, Of_Ground => True);
                  if Warning = "" then
                     declare
                        Water : constant Castle.Marks.Colour := (0.36, 0.91, 1.0, 0.85);
                        Above : constant Vec3 := (0.0, 0.0, 0.1);
                     begin
                        Castle.Marks.Strip (S.Landing + Above, S.Stand.Feet + Above, 0.07, C);
                        Castle.Marks.Strip (S.Stand.Feet + Above, S.Stand.Target + Above, 0.07, Water);
                        Castle.Marks.Strip (S.Stand.Feet + Above - S.U * 0.25, S.Stand.Feet + Above + S.U * 0.25,
                                            0.20, Water);
                     end;
                  end if;
               end if;
            end;
         when Castle.HUD.Stable =>
            --  the stable's box as it would be put down, and its path (or, refused, its outline)
            declare
               Plan : constant Castle.Colony.Box_Plan :=
                 Castle.Colony.Plan_Box (Castle.Colony.Stable_Box, Ground_Point (Cursor_Hit), Tools.Way);
            begin
               if Plan.Lot.Ok then
                  Tools.Preview_Bays := Plan.Where.Bays;
                  Tools.Extending := Plan.Where.Add_To > 0;
                  Castle.Zone_Marks.Show_Plan (Castle.Zone_Marks.Planned);
                  Castle.Zone_Marks.Show_Path_Line (Plan.Where.From, Plan.Where.To, Lay);
                  Tools.Warn := Castle.Text.To_Line ("");
               else
                  Castle.Zone_Marks.Show_Lot (Plan.Where.Corner, P.Z, Castle.Zone_Marks.Refused_C);
                  if Plan.Where.Ok then
                     Castle.Zone_Marks.Show_Path_Line (Plan.Where.From, Plan.Where.To, Castle.Zone_Marks.Refused_C);
                  end if;
                  Tools.Warn := Castle.Text.To_Line (Castle.Colony.Box_Refusal);
               end if;
            end;
         when Castle.HUD.Camp =>
            declare
               Plan : constant Castle.Colony.Lot_Plan := Castle.Colony.Plan_Camp (Ground_Point (Cursor_Hit));
            begin
               if Plan.Ok then
                  Castle.Zone_Marks.Show_Plan (Castle.Zone_Marks.Planned);
               elsif not Castle.Colony.Has_Camp then
                  Castle.Zone_Marks.Show_Lot
                    ([P + (-3.5, -3.5, 0.0), P + (3.5, -3.5, 0.0), P + (3.5, 3.5, 0.0), P + (-3.5, 3.5, 0.0)], P.Z,
                     Castle.Zone_Marks.Refused_C);
               end if;
            end;
            Castle.Marks.Strip (P + (-0.3, 0.0, 0.0), P + (0.3, 0.0, 0.0), 0.1, Zone);
            Castle.Marks.Strip (P + (0.0, -0.3, 0.0), P + (0.0, 0.3, 0.0), 0.1, Zone);
         when Castle.HUD.Edit =>
            null;
      end case;
   end Show_Tool_Preview;

   --  --pointer: "FRAME:command a b, FRAME:command, ..." into Script.
   procedure Parse_Script (S : String) is
      use Ada.Strings;
      use Ada.Strings.Fixed;
      From : Positive := S'First;

      procedure One (Item : String) is
         Colon : constant Natural := Index (Item, ":");
      begin
         if Trim (Item, Both) = "" then
            return;
         end if;
         if Colon = 0 or else Script_N = Script'Last then
            raise Constraint_Error with "--pointer: FRAME:command (at most" & Script'Last'Image & "), not " & Item;
         end if;
         declare
            Rest  : constant String := Trim (Item (Colon + 1 .. Item'Last), Both) & " ";
            Words : array (1 .. 3) of Unbounded_String;
            N     : Natural := 0;
            Start : Positive := Rest'First;
            E     : Script_Event;
         begin
            for K in Rest'Range loop
               if Rest (K) = ' ' then
                  if K > Start and then N < 3 then
                     N := N + 1;
                     Words (N) := To_Unbounded_String (Rest (Start .. K - 1));
                  end if;
                  Start := K + 1;
               end if;
            end loop;
            E.Frame := Natural'Value (Trim (Item (Item'First .. Colon - 1), Both));
            declare
               C : constant String := To_String (Words (1));
            begin
               E.Kind := (if C = "move" then Move elsif C = "rel" then Rel elsif C = "member" then To_Member
                          elsif C = "deer" then To_Deer elsif C = "ground" then To_Ground
                          elsif C = "click" then Click elsif C = "rclick" then RClick
                          elsif C = "wheel" then Wheel elsif C = "esc" then Esc
                          elsif C = "tool" then Tool
                          elsif C = "follow" then Eye_On
                          elsif C = "turn" then Turn_Held
                          elsif C = "play" then Hand_Over
                          else raise Constraint_Error with "--pointer: no command " & C);
            end;
            --  (tool NAME: the colony tool taken up, as its button takes it: stake, path, stockpile,
            --  camp, housing, stockyard, unzone, stable, remove, road, edit, look; for a still of what a
            --  click would do)
            if E.Kind = Tool then
               Words (2) := To_Unbounded_String
                 (Integer'Image (Castle.HUD.Tool_Mode'Pos (Castle.HUD.Tool_Mode'Value (To_String (Words (2))))));
            end if;
            E.A := (if N >= 2 then Float'Value (To_String (Words (2))) else 0.0);
            E.B := (if N >= 3 then Float'Value (To_String (Words (3))) else 0.0);
            Script_N := Script_N + 1;
            Script (Script_N) := E;
         end;
      end One;
   begin
      for K in S'Range loop
         if S (K) = ',' then
            One (S (From .. K - 1));
            From := K + 1;
         end if;
      end loop;
      if From <= S'Last then
         One (S (From .. S'Last));
      end if;
   end Parse_Script;

   procedure Parse is
      I : Positive := 1;
      function Arg (K : Natural) return String is (Argument (I + K));
   begin
      while I <= Argument_Count loop
         if Castle.Scenario.Parse (Scn, I) then
            null;                                  --  the colony's own options
         elsif Arg (0) = "--seed" then
            Seed := U64'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--at" then
            Start_X := Float'Value (Arg (1)); Start_Y := Float'Value (Arg (2)); I := I + 3;
            At_Set := True;
         elsif Arg (0) = "--view" then
            View_M := Float'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--size" then
            Width := Positive'Value (Arg (1)); Height := Positive'Value (Arg (2)); I := I + 3;
         elsif Arg (0) = "--workers" then
            Workers := Positive'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--frames" then
            Frames := Natural'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--shot" then
            Shot := To_Unbounded_String (Arg (1)); I := I + 2;
         elsif Arg (0) = "--aim-height" then
            Aim_Height := Float'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--cam" then
            Cam_Set := True;
            Cam_Yaw := Float'Value (Arg (1));
            Cam_Pitch := Float'Value (Arg (2));
            Cam_Dist := Float'Value (Arg (3));
            I := I + 4;
         elsif Arg (0) = "--pan" then
            Pan_X := Float'Value (Arg (1)); Pan_Y := Float'Value (Arg (2)); I := I + 3;
         elsif Arg (0) = "--pan-back" then      --  with --pan: there, and when that view has filled, back again
            Pan_Back := True; I := I + 1;
         elsif Arg (0) = "--hud" then
            --  comma list: help, survey, debug, none, noband, place, designate, a tab of the band's
            declare
               L : constant String := Arg (1);
               function Has (Name : String) return Boolean is
               begin
                  for K in L'First .. L'Last - Name'Length + 1 loop
                     if L (K .. K + Name'Length - 1) = Name then
                        return True;
                     end if;
                  end loop;
                  return False;
               end Has;
            begin
               Show.Help := Has ("help");
               Show.Survey := Has ("survey");
               Show.Debug := Has ("debug");
               Show.Visible := not Has ("none");
               Show.Band := not Has ("noband");
               Tools.Place := Has ("place");   --  start in place mode
               if Has ("designate") then       --  start in the zoning state, nothing in hand (Castle.Actions.Designate)
                  Tools.Mode := Castle.HUD.Look;
                  Tools.Designating := True;
               end if;
               Tools.Tab := (if Has ("stores") then Castle.HUD.Stores_Tab elsif Has ("camp") then Castle.HUD.Camp_Tab
                             elsif Has ("orders") then Castle.HUD.Orders_Tab
                             elsif Has ("skills") then Castle.HUD.Skills_Tab else Castle.HUD.People_Tab);
            end;
            I := I + 2;
         elsif Arg (0) = "--pointer" then
            Parse_Script (Arg (1)); I := I + 2;
         elsif Arg (0) = "--lineup" then
            Lineup_N := Natural'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--lineup-turn" then
            Lineup_Turn := Float'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--lineup-stack" then
            Lineup_Stack := Positive'Value (Arg (1)); Lineup_Straw := 0;
            if Lineup_Stack > 60 then
               raise Constraint_Error with "a covered pile holds 60 logs";
            end if;
            Lineup_Posed := True; I := I + 2;
         elsif Arg (0) = "--lineup-straw" then
            Lineup_Stack := Positive'Value (Arg (1)); Lineup_Straw := Positive'Value (Arg (2));
            if Lineup_Straw > Natural'Min (Lineup_Stack, Castle.Colony.Carry_Limit (Castle.Colony.Straw)) then
               raise Constraint_Error with "take up to one tie from the pile";
            end if;
            Lineup_Posed := True; I := I + 3;
         elsif Arg (0) = "--lineup-each" then
            Lineup_Each := Float'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--lineup-does" then
            --  stand, walk, pick, put_down, chop, sneak, aim, eat, lie, stir, sit_eat, sleep, dig
            Lineup_Does := Castle.Serfs.Motion_Kind'Value (Arg (1)); Lineup_Posed := True; I := I + 2;
         elsif Arg (0) = "--lineup-carries" then
            --  log, sheaf, sack, ladder, buckets, deer, bowl
            Lineup_Carries := Lineup_Load'Value (Arg (1)); Lineup_Posed := True; I := I + 2;
         elsif Arg (0) = "--walk" then
            if Walk_N < Walks'Last (1) then
               Walk_N := Walk_N + 1;
               for K in 1 .. 4 loop
                  Walks (Walk_N, K) := Float'Value (Argument (I + K));
               end loop;
            end if;
            I := I + 5;
         elsif Arg (0) = "--deer" then
            Deer_N := Natural'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--horses" then
            Horses_N := Natural'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--horses-back" then
            Horses_Back := Float'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--deer-walk" then
            if Deer_Walk_N < Deer_Walks'Last (1) then
               Deer_Walk_N := Deer_Walk_N + 1;
               for K in 1 .. 5 loop
                  Deer_Walks (Deer_Walk_N, K) := Float'Value (Argument (I + K));
               end loop;
            end if;
            I := I + 6;
         elsif Arg (0) = "--follow-deer" then
            Follow_Deer := True; I := I + 1;
         elsif Arg (0) = "--no-whole-back" then    --  a deer's two halves each over its own ground, as they were
            Castle.Animals.Whole_Back := False; I := I + 1;
         elsif Arg (0) = "--no-legs-fore-aft" then    --  a horse's knees and hocks bent toward its place from the
            Castle.Horses.Legs_Fore_Aft := False; I := I + 1;   --  world's origin, as they were
         elsif Arg (0) = "--no-deer-legs-fore-aft" then  --  a deer's knees and hocks bent toward its place from the
            Castle.Deer.Legs_Fore_Aft := False; I := I + 1;      --  world's origin, as they were
         elsif Arg (0) = "--deer-legs-fore-aft" then     --  the deer's legs mended as the horses' are (the default
            Castle.Deer.Legs_Fore_Aft := True; I := I + 1;       --  since 2026-11-28; still taken)
         elsif Arg (0) = "--no-sharp-horse" then      --  the horse's boxes and skin as they were (two boxes of a
            Castle.Horses.Sharp := False; I := I + 1;           --  body, a plank of a neck, a brick of a head)
         elsif Arg (0) = "--no-even-sides" then       --  a horse's mane down its throat, its eye, its strap and its
            Castle.Horses.Even_Sides := False; I := I + 1;      --  noseband unlike on its two sides, as they were
         elsif Arg (0) = "--no-birds" then
            Birds_On := False; I := I + 1;
         elsif Arg (0) = "--bird-stats" then
            Bird_Stats := True; I := I + 1;
         elsif Arg (0) = "--deer-stats" then       --  at the end: how long the deer's backs were drawn
            Deer_Stats := True; I := I + 1;
         elsif Arg (0) = "--follow" then
            Follow := True; I := I + 1;
         elsif Arg (0) = "--winter" then
            Force_Winter := True; I := I + 1;
         elsif Arg (0) = "--paths" then
            Show_Routes := True; I := I + 1;
         elsif Arg (0) = "--navmap" then
            Show_Map := True; I := I + 1;
         elsif Arg (0) = "--wellmap" then
            Show_Wells := True; I := I + 1;
         elsif Arg (0) = "--float" then
            Float_Window := True; I := I + 1;
         elsif Arg (0) = "--speed" then
            Tools.Speed := Natural'Min (240, Natural'Value (Arg (1))); I := I + 2;   --  the panel goes to 3
         elsif Arg (0) = "--log-hours" then
            Log_Hours := Float'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--record" then
            Record_Dir := To_Unbounded_String (Arg (1));
            Record_N := Natural'Value (Arg (2));
            Ada.Directories.Create_Path (Arg (1));   --  made if it isn't there
            I := I + 3;
         elsif Arg (0) = "--uiscale" then
            UI_Scale := Float'Value (Arg (1)); UI_Given := True; I := I + 2;
         elsif Arg (0) = "--settings" then
            Settings_Path := To_Unbounded_String (Arg (1)); Settings_Given := True; I := I + 2;
         elsif Arg (0) = "--mouse" then
            Mouse_Set := True;
            Mouse_PX := Float'Value (Arg (1));
            Mouse_PY := Float'Value (Arg (2));
            I := I + 3;
         elsif Arg (0) = "--noshadows" then
            Castle.Render.Shadows := False; I := I + 1;
         elsif Arg (0) = "--loadorder" then
            Castle.Render.Near_First := False; I := I + 1;
         elsif Arg (0) = "--noreflect" then
            Castle.Render.Reflections := False; I := I + 1;
         elsif Arg (0) = "--flatclouds" then
            Castle.Render.Volumetric := False; I := I + 1;
         elsif Arg (0) = "--hitch" then
            Hitch_Ms := Float'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--lights" then
            Test_Lights := Natural'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--moon" then
            Forced_Moon := Float'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--nostars" then
            Castle.Render.Stars := False; I := I + 1;
         elsif Arg (0) = "--nowet" then
            Castle.Render.Wetness := False; I := I + 1;
         elsif Arg (0) = "--wet" then
            Forced_Wet := Float'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--nomist" then
            Castle.Render.Mists := False; I := I + 1;
         elsif Arg (0) = "--mist" then
            Forced_Mist := Float'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--clouds" then
            Forced := To_Unbounded_String ("cover:" & Arg (1)); I := I + 2;
         elsif Arg (0) = "--weather" then
            Forced := To_Unbounded_String (Arg (1)); I := I + 2;
         elsif Arg (0) = "--snow-trails" or else Arg (0) = "--no-snow-trails" then
            Castle.Snow_Trails.Renderer.Enabled := Arg (0) = "--snow-trails"; I := I + 1;
         elsif Arg (0) = "--snow" then
            Forced_Snow := Float'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--day" then
            Day_Set := True;
            Start_Day := Float'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--drawn-still" then
            Drawn_Still := True; I := I + 1;
         elsif Arg (0) = "--timescale" then
            Time_Scale := Long_Float'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--time" then
            Start_Hour := Float'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--no-turn-floor" then
            Castle.Render.Set_Turn_Floor (False); I := I + 1;
         elsif Arg (0) = "--no-floor-clear" then
            Castle.Render.Turn_Floor_Clear := False; I := I + 1;
         elsif Arg (0) = "--no-floor-laid" then
            Castle.Render.Turn_Floor_Laid := False; I := I + 1;
         elsif Arg (0) = "--no-floor-grain" then
            Castle.Render.Turn_Floor_Grain := False; I := I + 1;
         elsif Arg (0) = "--floor-grain" then
            Castle.Render.Turn_Floor_Grain := True; I := I + 1;
         elsif Arg (0) = "--no-floor-shade" then
            Castle.Render.Turn_Floor_Shade := False; I := I + 1;
         elsif Arg (0) = "--light-hour" then
            Light_Hour := Float'Value (Arg (1)); I := I + 2;
            if Light_Hour not in 0.0 .. 24.0 then
               raise Constraint_Error with "light hour must be between 0 and 24";
            end if;
         elsif Arg (0) = "--clock-add" then
            Clock_Add := Float'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--msaa" then
            MSAA := Natural'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--novsync" then
            Vsync := False; I := I + 1;
         elsif Arg (0) = "--no-whole-map" then
            Whole_Map := False; I := I + 1;
         elsif Arg (0) = "--no-lod" then
            Far_On := False; I := I + 1;
         elsif Arg (0) = "--long-lod" then
            Castle.Lod.Long_Lod := True; I := I + 1;
         elsif Arg (0) = "--no-full-trees" then
            Castle.Mesher.Full_Trees := False; I := I + 1;
         elsif Arg (0) = "--no-far-shadows" then    --  (past the view's edge nothing casts or takes a shadow, as it was)
            Castle.Render.Far_Shadows := False; I := I + 1;
         elsif Arg (0) = "--no-ground-haze" then    --  (no haze on the ground and none at the map's rim)
            Castle.Render.Ground_Haze := False; I := I + 1;
         elsif Arg (0) = "--haze" then              --  (the ground haze this many times as thick; 1: as built)
            Castle.Render.Haze_Amount := Float'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--rim" then               --  (the map's rim goes into the haze over this many metres; 0: not)
            Castle.Render.Haze_Rim_M := Float'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--no-far-mirror" then     --  (far water mirrors the sky alone, as it did)
            Castle.Render.Far_Reflections := False; I := I + 1;
         elsif Arg (0) = "--no-shop-gables" then
            Shop_Gables := False; I := I + 1;
         elsif Arg (0) = "--no-fitted-rafters" then
            Castle.Mesher.Fitted_Rafters := False; I := I + 1;
         elsif Arg (0) = "--no-bay-verges" then
            Castle.Mesher.Bay_Verges := False; I := I + 1;
         elsif Arg (0) = "--no-full-thatch" then    --  (a dressed roof drawn thin, its edges straight, as it was)
            Castle.Mesher.Full_Thatch := False; I := I + 1;
         elsif Arg (0) = "--no-ragged-roof" then    --  (a dressed roof's top even, only its eaves and verges ragged)
            Castle.Mesher.Ragged_Surface := False; I := I + 1;
         elsif Arg (0) = "--no-trough-boards" then  --  (the horses' trough a bare crate, its sheaves on its top, as before)
            Trough_Boards := False; I := I + 1;
         elsif Arg (0) = "--no-wheel-roll" then     --  (the cart's wheels slide, as they did)
            Wheels_Roll := False; I := I + 1;
         elsif Arg (0) = "--no-pile-poses" then
            Pile_Poses := False; I := I + 1;
         elsif Arg (0) = "--no-rack-poses" then
            Rack_Poses := False; I := I + 1;
         elsif Arg (0) = "--no-rail-poses" then
            Rail_Poses := False; I := I + 1;
         elsif Arg (0) = "--no-cart-cargo" then
            Cart_Cargo := False; I := I + 1;
         elsif Arg (0) = "--no-crock-poses" then
            Crock_Poses := False; I := I + 1;
         elsif Arg (0) = "--no-shaft-grips" then
            Shaft_Grips := False; I := I + 1;
         elsif Arg (0) = "--no-lead-in-hand" then   --  (a horse's lead, its leader's arm and its head from the
            Lead_In_Hand := False; I := I + 1;      --  moment its leader sets out for it, as before)
         elsif Arg (0) = "--no-designate" then      --  (the colony's tools in a row and the zones drawn
            Castle.Actions.Designate := False; I := I + 1;       --  always, as before)
         elsif Arg (0) = "--no-path-marks" then     --  (nothing shown or said of what of a pulled path will
            Castle.Actions.Path_Marks := False; I := I + 1;   --  not be laid, as before)
         elsif Arg (0) = "--no-doors" then          --  (no leaf drawn in a doorway, as before)
            Doors_On := False; I := I + 1;
         elsif Arg (0) = "--no-stable-door" then    --  (no leaf in the stable's entrance, as before)
            Stable_Door_On := False; I := I + 1;
         elsif Arg (0) = "--leaf-stats" then        --  at the end: how the stable's leaf lay to the horses as drawn
            Leaf_Stats := True; I := I + 1;
         elsif Arg (0) = "--no-cover-thatch" then   --  (a covering's smoothed roof with texels of its own and its
            Castle.Props.Cover_Thatch := False; I := I + 1;   --  rounded edge a metre at a time, as before)
         elsif Arg (0) = "--turn-houses" then
            Turn_Houses := True; I := I + 1;
         elsif Arg (0) = "--no-dev-jobs" then       --  (a person's menu offers the opening jobs alone)
            Castle.Actions.Dev_Jobs := False; I := I + 1;
         elsif Arg (0) = "--no-window-trim" then    --  (no trim drawn round a window)
            Trims_On := False; I := I + 1;
         elsif Arg (0) = "--doors-open" then        --  (for stills: every door drawn open)
            Doors_Held := True; I := I + 1;
         elsif Arg (0) = "--wheel-turn" then        --  (for stills: the cart's wheels turned this far, radians)
            Cart_Roll := [others => Float'Value (Arg (1))]; I := I + 2;
         elsif Arg (0) = "--no-round-boulders" then --  (a boulder's edges and corners in steps, as they were)
            Castle.Mesher.Round_Boulders := False; I := I + 1;
         elsif Arg (0) = "--no-half-blocks" then
            Castle.Mesher.Half_Blocks := False; I := I + 1;
         elsif Arg (0) = "--no-boulder-feet" then   --  (a round boulder standing on the ground, as it did)
            Castle.Mesher.Boulder_Feet := False; I := I + 1;
         elsif Arg (0) = "--no-low-horizon" then    --  (the sun and the moon cut off at eye level, as they were)
            Castle.Render.Low_Horizon := False; I := I + 1;
         elsif Arg (0) = "--no-floor" then          --  (holes in the land show the sky, as they did)
            Castle.Render.Ground_Floor := False; I := I + 1;
         elsif Arg (0) = "--far-wait" then
            Far_Wait := True; I := I + 1;
         elsif Arg (0) = "--no-far-cull" then
            Castle.Render.Far_Cull := False; I := I + 1;
         elsif Arg (0) = "--settle" then           --  a scripted run goes on for N frames after all is in
            Settle_Frames := Natural'Value (Arg (1)); I := I + 2;
         --  The far land (Castle.Far; `docs/systems/rendering.md`, "The far land")
         --  is out of the game: John, 2026-11-15, "remove the old far land,
         --  but keep the functionality just comment it out or something, just
         --  in case".  Its code is all still there and still compiled; these
         --  two lines are what brought it in, and bring it back:
         --  elsif Arg (0) = "--far" then
         --     Castle.Render.Far_Land := True; I := I + 1;
         elsif Arg (0) = "--no-far" then            --  (the default since 2026-11-15; taken still)
            Castle.Render.Far_Land := False; I := I + 1;
         elsif Arg (0) = "--hold-wait" then
            Hold_Wait := True; I := I + 1;
         elsif Arg (0) = "--mem" then
            Show_Mem := True; I := I + 1;
         elsif Arg (0) = "--save-at" then
            Save_At := Natural'Value (Arg (1)); Save_At_Path := To_Unbounded_String (Arg (2)); I := I + 3;
         elsif Arg (0) = "--load-at" then
            Load_At := Natural'Value (Arg (1)); Load_At_Path := To_Unbounded_String (Arg (2)); I := I + 3;
         elsif Arg (0) = "--probe-block" then
            if Probe_N < Probes'Last then
               Probe_N := Probe_N + 1;
               Probes (Probe_N) := (Float'Value (Arg (1)), Float'Value (Arg (2)), Float'Value (Arg (3)));
            end if;
            I := I + 4;
         elsif Arg (0) = "--load" then
            Load_Path := To_Unbounded_String (Arg (1)); I := I + 2;
         elsif Arg (0) = "--save" then
            Save_Path := To_Unbounded_String (Arg (1)); I := I + 2;
         elsif Arg (0) = "--fill" then
            for K in 1 .. 6 loop
               Fill_Box (K) := Float'Value (Argument (I + K));
            end loop;
            Fill_Set := True; I := I + 7;
         elsif Arg (0) = "--simticks" then
            Sim_Ticks := Natural'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--no-cloth" then      --  the cloaks as they were: boxes on the body, laid over a sleeper
            Cloth_On := False; I := I + 1;
         elsif Arg (0) = "--no-form" then       --  the serfs as they were: no neck, nose, cap, shoulders or belt
            Castle.Bodies.More_Form := False; I := I + 1;
         elsif Arg (0) = "--no-stack-steps" then
            Castle.Colony.Set_Stack_Steps (False); I := I + 1;
         elsif Arg (0) = "--no-site-drops" then
            Castle.Colony.Set_Site_Drops (False); I := I + 1;
         elsif Arg (0) = "--no-hand-drops" then
            Castle.Colony.Set_Hand_Drops (False); I := I + 1;
         elsif Arg (0) = "--no-camp-choices" then
            Castle.Colony.Set_Camp_Choices (False); I := I + 1;
         elsif Arg (0) = "--no-site-detours" then
            Castle.Colony.Set_Site_Detours (False); I := I + 1;
         elsif Arg (0) = "--no-cargo-steps" then
            Castle.Colony.Set_Cargo_Steps (False); I := I + 1;
         elsif Arg (0) = "--no-crock-steps" then
            Castle.Colony.Set_Crock_Steps (False); I := I + 1;
         elsif Arg (0) = "--no-wait-for-crock" then
            Castle.Colony.Set_Wait_For_Crock (False); I := I + 1;
         elsif Arg (0) = "--no-clear-turns" then
            Castle.Colony.Set_Clear_Turns (False); I := I + 1;
         elsif Arg (0) = "--no-forest-frontage" then
            Castle.Colony.Set_Forest_Frontage (False); I := I + 1;
         elsif Arg (0) = "--no-gable-lifts" then
            Castle.Colony.Set_Gable_Lifts (False); I := I + 1;
         elsif Arg (0) = "--no-dismantling" then
            Castle.Construction.Show_Dismantling := False; I := I + 1;
         elsif Arg (0) = "--no-frame-steps" then
            Castle.Colony.Set_Frame_Steps (False); I := I + 1;
         elsif Arg (0) = "--no-ladder-returns" then
            Castle.Colony.Set_Ladder_Returns (False); I := I + 1;
         elsif Arg (0) = "--no-idle-returns" then
            Castle.Colony.Set_Idle_Returns (False); I := I + 1;
         elsif Arg (0) = "--no-ladder-logs" then
            Castle.Colony.Set_Ladder_Logs (False); I := I + 1;
         elsif Arg (0) = "--no-ladder-handling" then
            Castle.Colony.Set_Ladder_Handling (False); I := I + 1;
         elsif Arg (0) = "--no-climbing" then
            Castle.Colony.Set_Climbing (False); I := I + 1;
         elsif Arg (0) = "--no-rack-orders" then
            Castle.Colony.Set_Rack_Orders (False); I := I + 1;
         elsif Arg (0) = "--no-sickles" then
            Castle.Colony.Set_Sickles (False); I := I + 1;
         elsif Arg (0) = "--no-site-tools" then
            Castle.Colony.Set_Site_Tools (False); I := I + 1;
         elsif Arg (0) = "--no-task-tools" then
            Castle.Colony.Set_Task_Tools (False); I := I + 1;
         elsif Arg (0) = "--no-serf-detail" then
            Castle.Bodies.Serf_Detail := False; I := I + 1;
         elsif Arg (0) = "--no-reference-body" then   --  the serfs as they were before the bought skeleton's proportions
            Castle.Bodies.Reference_Body := False; I := I + 1;
         elsif Arg (0) = "--no-head-shape" then   --  the reference body's head as it was before his eight characters
            Castle.Bodies.Head_Shape := False; I := I + 1;
         elsif Arg (0) = "--no-elbow-out" then   --  the reference body's elbow about the arm's middle line, as it was
            Castle.Bodies.Elbow_Out := False; I := I + 1;
         elsif Arg (0) = "--no-straight-forearm" then   --  the reference body's forearm narrowing to the wrist, as it was
            Castle.Bodies.Straight_Forearm := False; I := I + 1;
         elsif Arg (0) = "--no-elbow-shirt" then   --  a bare forearm's elbow as it was, its skin under a dark ring
            Castle.Bodies.Elbow_Shirt := False; I := I + 1;
         elsif Arg (0) = "--no-long-forearm" then   --  the reference body's forearm as it was, shorter than the upper arm
            Castle.Bodies.Long_Forearm := False; I := I + 1;
         elsif Arg (0) = "--no-axe-grip" then   --  the low chop's axe held as it was, the dominant hand at its end
            Castle.Serfs.Axe_Grip := False; I := I + 1;
         elsif Arg (0) = "--no-axe-edge" then   --  the low chop's axe turned as it was, its flat to the trunk
            Castle.Serfs.Axe_Edge := False; I := I + 1;
         elsif Arg (0) = "--no-clear-of-head" then   --  the reference body's eating, aiming and chopping as they were
            Castle.Serfs.Clear_Of_Head := False; I := I + 1;
         elsif Arg (0) = "--no-across-back" then   --  a deer carried as it was, through the reference body's head
            Castle.Serfs.Across_Back := False; I := I + 1;
         elsif Arg (0) = "--no-loads-clear" then   --  a load on the shoulder as it was, beside the reference body's head
            Castle.Serfs.Loads_Clear := False; I := I + 1;
         elsif Arg (0) = "--no-load-grip" then
            Castle.Serfs.Load_Grip := False; I := I + 1;
         elsif Arg (0) = "--no-building-tools" then
            Castle.Serfs.Building_Tools := False; I := I + 1;
         elsif Arg (0) = "--no-bowl-shape" then   --  the bowl of one box, 18 cm, as it was
            Castle.Props.Bowl_Shape := False; I := I + 1;
         elsif Arg (0) = "--no-kit-with-loads" then   --  the kit cart's sacks alone while it carries loads, as before
            Castle.Props.Kit_With_Loads := False; I := I + 1;
         elsif Arg (0) = "--no-bowl" then   --  no bowl to eat from, the hands as they were
            Castle.Serfs.Bowls := False; I := I + 1;
         elsif Arg (0) = "--no-turn-pace" then     --  a building's turn put on a figure over six metres, and in a third of a second, as before
            Castle.Serfs.Turn_Paced := False; I := I + 1;
         elsif Arg (0) = "--no-stable-kept" then   --  a slanting stable's builder drawn through its turn only while it has a block, as before
            Stable_Kept := False; I := I + 1;
         elsif Arg (0) = "--no-earth-shovels" then   --  a shovel at every bout at the stable, its blocks' laying too, as before
            Earth_Shovels := False; I := I + 1;
         elsif Arg (0) = "--no-dig-held" then   --  the shovel's hands and its drawing as before
            Castle.Serfs.Dig_Held := False; I := I + 1;
         elsif Arg (0) = "--no-kept-on-ground" then   --  a figure on its own block column's ground, down a hole its place steps over, as before
            Castle.Serfs.Kept_On_Ground := False; I := I + 1;
         elsif Arg (0) = "--no-shovel" then   --  earth moved as before, crouched and reaching, no shovel
            Castle.Serfs.Shovels := False; I := I + 1;
         elsif Arg (0) = "--no-rest-arms" then   --  the reference body's arms at rest as they were (no elbows out)
            Castle.Serfs.Rest_Arms := False; I := I + 1;
         elsif Arg (0) = "--no-voxel" then   --  the serfs drawn as boxes, as they were (not as voxel parts)
            Castle.Bodies.Voxels.Voxel_People := False; I := I + 1;
         elsif Arg (0) = "--no-cloak-fit" then  --  a sleeper's cloak kept off its body's middle lines alone, as it was
            Cloak_Fit := False; I := I + 1;
         elsif Arg (0) = "--no-chest-hands" then   --  eating, the hands where they were (the arms behind the back)
            Castle.Serfs.Hands_Before_Chest := False; I := I + 1;
         elsif Arg (0) = "--full-summaries" then   --  each stack's ground summary kept whole, as it always was
            Castle.World_Blocks.Small_Summaries := False; I := I + 1;
         elsif Arg (0) = "--no-cutaway" then    --  no roof or wall cleared (the H key's third way, for a scripted run)
            Castle.Cutaway.Set_View (Castle.Cutaway.None); I := I + 1;
         elsif Arg (0) = "--all-roofs" then     --  every house cleared (the H key's second way)
            Castle.Cutaway.Set_View (Castle.Cutaway.Full); I := I + 1;
         elsif Arg (0) = "--nofalls" then      --  falls drawn as they were: a curtain on the face, a film on a slope
            Castle.Falls.Set_On (False); I := I + 1;
         elsif Arg (0) = "--throw" then        --  the share of the lip's simulated speed a fall's sheet leaves with
            Castle.Falls.Set_Throw (Float'Value (Arg (1))); I := I + 2;
         elsif Arg (0) = "--flowmap" then
            Flow_Debug := True; I := I + 1;
         elsif Arg (0) = "--watersteps" then
            Water_Steps := Natural'Value (Arg (1)); I := I + 2;
         elsif Arg (0) = "--late" then
            Dig_Late := True; I := I + 1;
         elsif Arg (0) = "--puddle" then
            --  X0 Y0 Z0 X1 Y1 Z1 depth (metres): water poured on the ground
            --  there once the view is loaded, reported like a dug box
            if Dig_Count < Dig_Boxes'Last (1) then
               Dig_Count := Dig_Count + 1;
               for K in 1 .. 6 loop
                  Dig_Boxes (Dig_Count, K) := Float'Value (Argument (I + K));
               end loop;
               Pour_Of (Dig_Count) := Float'Value (Argument (I + 7));
            end if;
            Dig_Set := True; I := I + 8;
         elsif Arg (0) = "--dig" then
            if Dig_Count < Dig_Boxes'Last (1) then
               Dig_Count := Dig_Count + 1;
               for K in 1 .. 6 loop
                  Dig_Boxes (Dig_Count, K) := Float'Value (Argument (I + K));
               end loop;
            end if;
            Dig_Set := True; I := I + 7;
         else
            raise Constraint_Error with "unknown option " & Arg (0);
         end if;
      end loop;
   end Parse;

   --  A scripted box's corners in blocks (from metres; the far corner inclusive).
   function Box (B, K : Positive) return Integer is
     (Integer (Dig_Boxes (B, K) * 4.0) - (if K > 3 then 1 else 0));

   --  Rebuild a loaded stack after edits, ahead of everything else.
   procedure Remesh (CX, CY : Integer) is
   begin
      if CX in 0 .. Chunks_XY - 1 and then CY in 0 .. Chunks_XY - 1
        and then States (CX, CY) = Loaded and then not Pending (CX, CY)
      then
         Pending (CX, CY) := True;
         Rebuilding := Rebuilding + 1;
         Castle.Streaming.Request (CX, CY, -1.0,
            Castle.Water.View_Of (CX, CY), Castle.Water.Version (CX, CY));
      end if;
   end Remesh;

   --  The trunk's first cut switches its entire crown back to the
   --  original shape, so the same edits remove it at every distance.
   procedure Refresh_Crowns (Xa, Ya, Xb, Yb : Integer) is
      Reach : constant := Castle.Flora.Tree_Reach + 2;  --  widest trunk
      X0 : constant Integer := Integer'Max (0, Xa - Reach);
      Y0 : constant Integer := Integer'Max (0, Ya - Reach);
      X1 : constant Integer := Integer'Min (Size_B - 1, Xb + Reach);
      Y1 : constant Integer := Integer'Min (Size_B - 1, Yb + Reach);
   begin
      Far_Touch (X0, Y0, X1, Y1);
      for X in X0 / Chunk_B .. X1 / Chunk_B loop
         for Y in Y0 / Chunk_B .. Y1 / Chunk_B loop
            if Pending (X, Y) or else States (X, Y) = Requested then
               Crown_Retry (X, Y) := True;
            else
               Remesh (X, Y);
            end if;
         end loop;
      end loop;
   end Refresh_Crowns;

   --  Dig out (M = Air) or fill (M solid) the block box X0..X1, Y0..Y1,
   --  Z0..Z1.  Digging takes whatever is there; filling only takes air,
   --  water and plants.  A 1 m brick wholly inside the box is one brick edit
   --  when digging, or when all of it would take the fill; the rest are
   --  block edits.  Force takes every block (the scripted dig at the start,
   --  before anything is loaded to look at).
   procedure Edit_Box (X0, Y0, Z0, X1, Y1, Z1 : Integer; M : Material; Force : Boolean := False) is
      Changed : Natural := 0;

      function Takes (X, Y, Z : Integer) return Boolean is
         Now : constant Material := Castle.World_Blocks.Block_At (X, Y, Z).Mat;
      begin
         return Force
           or else (M = Air and then Now /= Air)
           or else (M /= Air and then Class_Of (Now) /= Solid and then Now /= M);
      end Takes;

      --  (what is there now, this edit's blocks too: the column is noted as edited only below)
      function Mat_Now (X, Y, Z : Integer) return Material is
         B : Block;
      begin
         return (if Castle.Edits.Find (X, Y, Z, B) then B.Mat else Castle.World_Blocks.Block_At (X, Y, Z).Mat);
      end Mat_Now;

      Xa : constant Integer := Integer'Max (0, X0);
      Ya : constant Integer := Integer'Max (0, Y0);
      Za : constant Integer := Integer'Max (0, Z0);
      Xb : constant Integer := Integer'Min (Size_B - 1, X1);
      Yb : constant Integer := Integer'Min (Size_B - 1, Y1);
      Zb : constant Integer := Integer'Min (Height_B - 1, Z1);
   begin
      for Bi in Xa / 4 .. Xb / 4 loop
         for Bj in Ya / 4 .. Yb / 4 loop
            for Bk in Za / 4 .. Zb / 4 loop
               declare
                  Lx : constant Integer := Integer'Max (Xa, 4 * Bi);
                  Hx : constant Integer := Integer'Min (Xb, 4 * Bi + 3);
                  Ly : constant Integer := Integer'Max (Ya, 4 * Bj);
                  Hy : constant Integer := Integer'Min (Yb, 4 * Bj + 3);
                  Lz : constant Integer := Integer'Max (Za, 4 * Bk);
                  Hz : constant Integer := Integer'Min (Zb, 4 * Bk + 3);
                  Whole : constant Boolean :=
                    Hx - Lx = 3 and then Hy - Ly = 3 and then Hz - Lz = 3;
                  Taking : Natural := 0;
               begin
                  for X in Lx .. Hx loop
                     for Y in Ly .. Hy loop
                        for Z in Lz .. Hz loop
                           if Takes (X, Y, Z) then
                              Taking := Taking + 1;
                           end if;
                        end loop;
                     end loop;
                  end loop;
                  if Taking = 0 then
                     null;
                  elsif Whole and then (M = Air or else Taking = 64) then
                     Castle.Edits.Set_Brick (Lx, Ly, Lz, M);
                     Changed := Changed + Taking;
                  else
                     for X in Lx .. Hx loop
                        for Y in Ly .. Hy loop
                           for Z in Lz .. Hz loop
                              if Takes (X, Y, Z) then
                                 Castle.Edits.Set (X, Y, Z, (Mat => M, State => 0));
                                 Changed := Changed + 1;
                              end if;
                           end loop;
                        end loop;
                     end loop;
                  end if;
               end;
            end loop;
         end loop;
      end loop;
      --  what grew on ground dug out from under it goes with it (John,
      --  2026-11-13: "dirt having been removed, and the grass stays in the
      --  air"): a plant is never left over a hole
      if M = Air and then Zb + 1 < Height_B then
         for X in Xa .. Xb loop
            for Y in Ya .. Yb loop
               for Z in Zb + 1 .. Integer'Min (Height_B - 1, Zb + 3) loop
                  exit when Mat_Now (X, Y, Z) not in Tall_Grass | Wild_Grain | Wild_Vegetables
                    or else Mat_Now (X, Y, Z - 1) /= Air;
                  Castle.Edits.Set (X, Y, Z, Air_Block);
                  Changed := Changed + 1;
               end loop;
            end loop;
         end loop;
      end if;
      if Changed > 0 then
         for X in Xa .. Xb loop
            for Y in Ya .. Yb loop
               Castle.Water.About_To_Change (X, Y);  --  the water round it wakes, as it lay
               Castle.World_Blocks.Note_Edit (X, Y);
               Castle.Snow_Trails.Forget (X, Y);
               Castle.World_Blocks.Reground (X, Y, Za, (if M = Air then Integer'Min (Height_B - 1, Zb + 3) else Zb));
               Castle.Water.Ground_Changed (X, Y);
            end loop;
         end loop;
         if Castle.Mesher.Full_Trees and then (M = Air or else Force) then
            Refresh_Crowns (Xa, Ya, Xb, Yb);
         else
            Far_Touch (Xa, Ya, Xb, Yb);
            for CX in Integer'Max (0, Xa - 1) / Chunk_B .. Integer'Min (Size_B - 1, Xb + 1) / Chunk_B loop
               for CY in Integer'Max (0, Ya - 1) / Chunk_B .. Integer'Min (Size_B - 1, Yb + 1) / Chunk_B loop
                  Remesh (CX, CY);
               end loop;
            end loop;
         end if;
      end if;
   end Edit_Box;

   --  The colony's own edits (a bush picked, a path laid, the stake raised):
   --  the bookkeeping the player's get in Edit_Box, a block at a time, and
   --  the stacks round them remeshed once a frame (Flush_Colony_Edits).
   procedure Note_Dirty (CX, CY : Integer) is
   begin
      for K in 1 .. Dirty_N loop
         if Dirty (K).CX = CX and then Dirty (K).CY = CY then
            return;
         end if;
      end loop;
      if Dirty_N < Dirty'Last then
         Dirty_N := Dirty_N + 1;
         Dirty (Dirty_N) := (CX, CY);
      end if;
   end Note_Dirty;

   procedure Frame_Write (Bx, By, Bz : Integer; B : Block) is
   begin
      Castle.Edits.Set_Frame (Bx, By, Bz, B);
      Castle.Snow_Trails.Forget (Bx, By);
      Far_Touch (Bx, By, Bx, By);
      Note_Dirty (Bx / Chunk_B, By / Chunk_B);
   end Frame_Write;

   procedure Colony_Write (Bx, By, Bz : Integer; B : Block) is
   begin
      if Bx not in 0 .. Size_B - 1 or else By not in 0 .. Size_B - 1 or else Bz not in 0 .. Height_B - 1 then
         return;
      end if;
      Castle.Edits.Set (Bx, By, Bz, B);
      Far_Touch (Bx, By, Bx, By);
      Castle.Water.About_To_Change (Bx, By);
      Castle.World_Blocks.Note_Edit (Bx, By);
      Castle.Snow_Trails.Forget (Bx, By);
      Castle.World_Blocks.Reground (Bx, By, Bz, Bz);
      Castle.Water.Ground_Changed (Bx, By);
      for CX in Integer'Max (0, Bx - 1) / Chunk_B .. Integer'Min (Size_B - 1, Bx + 1) / Chunk_B loop
         for CY in Integer'Max (0, By - 1) / Chunk_B .. Integer'Min (Size_B - 1, By + 1) / Chunk_B loop
            Note_Dirty (CX, CY);
         end loop;
      end loop;
   end Colony_Write;

   --  Recreate the soil relief from the turned metres, including on
   --  older saves. Publish only the edge of the latest stroke. A worker
   --  sees the relief at the same generation as the rest of its edits.
   Beds : array (1 .. Castle.Colony.Max_Zones) of Castle.Arable.Lands;
   Bed_Zones : Natural := 0;
   procedure Update_Beds is
      package A renames Castle.Arable;
      Count : constant Natural := Castle.Colony.Zone_Count;
      procedure Draw (S : A.Strip; First : Natural; Clear : Boolean) is
      begin
         for K in First .. S.Bed.Turned - 1 loop
            declare
               P : constant Vec3 := A.Row_Centre (S, K);
               I : constant Integer := Integer (P.X * 4.0);
               J : constant Integer := Integer (P.Y * 4.0);
            begin
               for X in I - 3 .. I + 3 loop
                  for Y in J - 3 .. J + 3 loop
                     declare
                        Rise : constant Natural := Castle.Grading.Ridge (S, X, Y);
                     begin
                        if Rise > 0 then
                           Castle.Edits.Set_Ridge (X, Y, (if Clear then 0 else Interfaces.Unsigned_8 (Rise)));
                        end if;
                     end;
                  end loop;
               end loop;
               for X in (I - 4) / Chunk_B .. (I + 3) / Chunk_B loop
                  for Y in (J - 4) / Chunk_B .. (J + 3) / Chunk_B loop
                     Note_Dirty (X, Y);
                  end loop;
               end loop;
            end;
         end loop;
      end Draw;
   begin
      if not Castle.Mesher.Half_Blocks then
         return;
      end if;
      --  Clear all withdrawn strips first. Merging zones can move an
      --  unchanged farm to another slot.
      for Z in 1 .. Bed_Zones loop
         for N in A.Number loop
            declare
               Old : A.Strip renames Beds (Z) (N);
            begin
               if Old.Bed.Turned > 0 then
                  declare
                     S : constant A.Strip := (if Z <= Count then Castle.Colony.Field_At (Z, N) else (others => <>));
                  begin
                     if Old.Centre /= S.Centre or else Old.Way /= S.Way or else Old.Bays /= S.Bays
                       or else Old.Bed.Turned > S.Bed.Turned
                     then
                        Draw (Old, 0, True);
                        Old := (others => <>);
                     end if;
                  end;
               end if;
            end;
         end loop;
      end loop;
      Bed_Zones := Count;
      for Z in 1 .. Count loop
         for N in A.Number loop
            declare
               S : constant A.Strip := Castle.Colony.Field_At (Z, N);
               Old : A.Strip renames Beds (Z) (N);
            begin
               if S.Bed.Turned > Old.Bed.Turned then
                  Draw (S, Old.Bed.Turned, False);
                  Old := S;
               end if;
            end;
         end loop;
      end loop;
   end Update_Beds;

   procedure Flush_Colony_Edits is
   begin
      Update_Beds;
      for K in 1 .. Dirty_N loop
         Remesh (Dirty (K).CX, Dirty (K).CY);
      end loop;
      Dirty_N := 0;
   end Flush_Colony_Edits;

   --  Ask for every stack inside the view circle, let go of those that fell
   --  out of it, and upload finished meshes.
   --  Surface water (see Castle.Render): each loaded stack's open-sky
   --  water is drawn as surface cells over texels holding its levels.  A
   --  resting stack shows the generated water, with the level read from
   --  the 1 m surface so rivers slope smoothly instead of in block steps;
   --  a simulated stack covers every column (water may come anywhere) and
   --  its texels follow the simulation each tick, the shader blending
   --  between the last two.
   type Block_Access is access Castle.Render.Surface_Block;
   procedure Free_Block is new Ada.Unchecked_Deallocation (Castle.Render.Surface_Block, Block_Access);
   procedure Free_Quads is new Ada.Unchecked_Deallocation (Castle.Mesher.Quad_Array, Castle.Mesher.Quad_Access);
   package Mirror_Maps is new Ada.Containers.Ordered_Maps (Integer, Block_Access);
   Mirrors         : Mirror_Maps.Map;          --  what each moving stack last showed
   Last_Water_Tick : Time := Clock;

   function Stack_Key (CX, CY : Integer) return Integer is (CX * 4096 + CY);

   --  The generated water's level (rows) at a block column: the level
   --  source water rests at (Castle.Geology.Water_Level), so a stack drawn
   --  at rest and the same stack simulated lie at one height.
   function Wet_Level (Bx, By, Floor, Rows : Integer) return Float is
     (Castle.Geology.Water_Level (W, Bx, By, Floor, Rows));

   type Wet_Grid is array (0 .. 31, 0 .. 31) of Boolean;

   --  Which stacks are meshed with the second cells a fall's sheet is
   --  drawn with (Castle.Falls): those a sheet has stood over since they
   --  were loaded.  A stack is built again the first time one comes over
   --  it, once (a fall whose tip only reaches a stack on its pulses would
   --  otherwise have it built again on every one).
   type Air_Grid is array (0 .. Chunks_XY - 1, 0 .. Chunks_XY - 1) of Boolean with Pack;
   type Air_Grid_Access is access Air_Grid;
   Air_Wanted : constant Air_Grid_Access := new Air_Grid'[others => [others => False]];
   Air_Builds : Natural := 0;               --  stacks built again for it (reported by --frames runs)

   --  A stack's surface texels: the simulation's water if it is simulated,
   --  else the generated water (a lake column at its pool's level now).
   procedure Make_Texels (CX, CY : Integer; Summary : Castle.Water.Summary_Access;
                          Tex : out Castle.Render.Surface_Block; Wet : out Wet_Grid; Have : out Boolean)
   is
      use type Interfaces.Unsigned_8;
      use type Interfaces.Integer_16;
      use type Castle.Water.Summary_Access;
      Live : Castle.Water.Surface_Grid;
   begin
      Wet := (others => (others => False));
      Castle.Water.Surface (CX, CY, Live, Have);
      for X in 0 .. 31 loop
         for Y in 0 .. 31 loop
            declare
               Floor : Float := Float (Height_B);
               Level : Float := Float (Height_B);
            begin
               if Have then
                  Floor := Live (X, Y).Floor;
                  Level := Live (X, Y).Level;
                  Wet (X, Y) := Floor < Float (Height_B);
               elsif Summary /= null and then Summary (X, Y).N >= 1 then
                  declare
                     T : constant Castle.Water.Short_Stretch := Summary (X, Y).S (1);
                  begin
                     Floor := Float (T.Floor);
                     Level := (if T.Water > 0
                               then Wet_Level (CX * 32 + X, CY * 32 + Y, Integer (T.Floor), Integer (T.Water))
                               else Floor);

                     Wet (X, Y) := T.Water > 0;
                  end;
               end if;
               Tex (Y, X) := (Prev => Level, Cur => Level, Floor => Floor,
                              Air => Castle.Falls.Air (CX * 32 + X, CY * 32 + Y));
            end;
         end loop;
      end loop;
   end Make_Texels;

   procedure Show_Surface (CX, CY : Integer; M : in out Castle.Mesher.Mesh;
                           Summary : Castle.Water.Summary_Access)
   is
      use Castle.Render;
      use type Interfaces.Unsigned_32;
      use type Castle.Mesher.Quad_Access;
      Tex   : Surface_Block;
      Wet   : Wet_Grid;
      Have  : Boolean;
      Cells : Natural := 0;
      Sheet : Boolean;                     --  a fall's sheet stands over it: the second cells too
   begin
      Make_Texels (CX, CY, Summary, Tex, Wet, Have);
      if Castle.Falls.Over (CX, CY) then
         Air_Wanted (CX, CY) := True;
      end if;
      Sheet := Have and then Air_Wanted (CX, CY);
      for X in 0 .. 31 loop
         for Y in 0 .. 31 loop
            if Wet (X, Y) then
               Cells := Cells + 1;
            end if;
         end loop;
      end loop;
      Set_Surface (CX * 32, CY * 32, Tex);
      if Have and then Castle.Water.Is_Awake (CX, CY) then
         declare
            K : constant Integer := Stack_Key (CX, CY);
         begin
            if Mirrors.Contains (K) then
               Mirrors (K).all := Tex;
            else
               Mirrors.Insert (K, new Surface_Block'(Tex));
            end if;
         end;
      end if;
      if Cells > 0 then
         declare
            Old   : Castle.Mesher.Quad_Access := M.Water;
            N_Old : constant Natural := Castle.Mesher.Count (Old);
            --  (under a fall's sheet the columns get a second cell each,
            --  six faces: Castle.Falls)
            Q     : constant Castle.Mesher.Quad_Access :=
              new Castle.Mesher.Quad_Array (1 .. N_Old + Cells * (if Sheet then 11 else 5));
            I     : Natural := N_Old;
            Mat   : constant Interfaces.Unsigned_32 :=
              Interfaces.Unsigned_32 (Material'Pos (Castle.Blocks.Water));
         begin
            if Old /= null then
               Q (1 .. N_Old) := Old.all;
               Free_Quads (Old);
            end if;
            for X in 0 .. 31 loop
               for Y in 0 .. 31 loop
                  if Wet (X, Y) then
                     for Face in 0 .. 4 loop          --  four sides and the top
                        I := I + 1;
                        Q (I) := (W0 => Interfaces.Unsigned_32 (X)
                                        or Interfaces.Shift_Left (Interfaces.Unsigned_32 (Y), 5)
                                        or Interfaces.Shift_Left (Interfaces.Unsigned_32 (Face), 25)
                                        or 16#1000_0000#,
                                  W1 => Interfaces.Shift_Left (Mat, 8));
                     end loop;
                     if Sheet then
                        for Face in 0 .. 5 loop       --  the sheet: its sides, top and underside (z = 1)
                           I := I + 1;
                           Q (I) := (W0 => Interfaces.Unsigned_32 (X)
                                           or Interfaces.Shift_Left (Interfaces.Unsigned_32 (Y), 5)
                                           or Interfaces.Shift_Left (Interfaces.Unsigned_32'(1), 10)
                                           or Interfaces.Shift_Left (Interfaces.Unsigned_32 (Face), 25)
                                           or 16#1000_0000#,
                                     W1 => Interfaces.Shift_Left (Mat, 8));
                        end loop;
                     end if;
                  end if;
               end loop;
            end loop;
            M.Water := Q;
         end;
      end if;
   end Show_Surface;

   --  A loaded stack's texels again, at rest (its pool moved, or it dried).
   procedure Refresh_Texels (CX, CY : Integer) is
      Tex  : Castle.Render.Surface_Block;
      Wet  : Wet_Grid;
      Have : Boolean;
   begin
      if States (CX, CY) = Loaded and then not Mirrors.Contains (Stack_Key (CX, CY)) then
         Make_Texels (CX, CY, Castle.World_Blocks.Summary_Of (CX, CY), Tex, Wet, Have);
         Castle.Render.Set_Surface (CX * 32, CY * 32, Tex);
      end if;
   end Refresh_Texels;

   --  A loaded stack's texels written again whatever its water is doing: it
   --  has come back into the surface texture's window (Castle.Render, "a
   --  slot is its window stack's alone"), its slot having been another's or
   --  hidden while the camera was far off.  Awake, the texels of its last
   --  tick; at rest, its pool's.
   procedure Own_Texels (CX, CY : Integer) is
      K : constant Integer := Stack_Key (CX, CY);
   begin
      if Mirrors.Contains (K) then
         Castle.Render.Set_Surface (CX * 32, CY * 32, Mirrors.Element (K).all);
      else
         declare
            Tex  : Castle.Render.Surface_Block;
            Wet  : Wet_Grid;
            Have : Boolean;
         begin
            Make_Texels (CX, CY, Castle.World_Blocks.Summary_Of (CX, CY), Tex, Wet, Have);
            Castle.Render.Set_Surface (CX * 32, CY * 32, Tex);
         end;
      end if;
   end Own_Texels;

   --  Source water and drying: what a resting river column can give a step
   --  (its share of the discharge), and what a floor soaks up (mm a game
   --  hour: sand and gravel fast, soil steadily, clay barely, rock and
   --  anything laid not at all).
   function River_Supply (Bx, By : Integer) return Natural is
      Q : constant Float := Float'Max (0.36, Castle.Currents.Discharge (Bx / 4, By / 4));
      B : constant Float := Float'Max (1.5, Float'Min (24.0, 5.0 * Sqrt (Q)));
   begin
      --  Q / B m^2/s over a 0.25 m column face for 0.025 s, as depth on a
      --  0.0625 m^2 column, at 262,144 units a metre
      return Natural (Float'Min (1.0E6, Q / B * 26_214.0));
   end River_Supply;

   --  What an awake source column below its level gets back a step, at
   --  most: of a river a share of what it carries past (an eighth of the
   --  column's own flow), of a lake what stands behind it (first values).
   Lake_Refill : constant := 256;             --  units a step: 4 cm a second

   function Source_Refill (Bx, By : Integer) return Natural is
     (if Bx in 0 .. Size_B - 1 and then By in 0 .. Size_B - 1
        and then W.Kind (Castle.Fields.Idx (Bx / 4, By / 4)) in Castle.Maps.Lake
      then Lake_Refill else River_Supply (Bx, By) / 8);

   function Seep_Rate (Bx, By, Row : Integer) return Float is
      M : constant Material := Castle.World_Blocks.Block_At (Bx, By, Row).Mat;
   begin
      return (case M is
                 when Sand => 25.0,
                 when Gravel | Placer_Gravel => 40.0,
                 when Dirt | Grass => 8.0,
                 when Clay => 0.5,
                 when Sandstone => 2.0,
                 when Limestone => 0.5,
                 when Deep => 4.0,
                 when Crown | Tall_Grass | Wild_Grain | Wild_Vegetables | Berry_Bush | Bare_Bush => 15.0,
                 when others => 0.0);
   end Seep_Rate;

   Last_Dry : Castle.Climate.Game_Hours := 0.0;

   --  Once a game minute: the weather's evaporation (tuned for play: about
   --  2 mm an hour in warm sun, none in rain or frost, so a puddle on rock
   --  lasts a day or so and a stone cistern a season), frozen ground soaks
   --  nothing up.
   procedure Dry_Water is
      Hours : constant Float := Float (Game_Clock - Last_Dry);
   begin
      if Hours < 0.0 or else Hours > 24.0 then
         Last_Dry := Game_Clock;               --  the clock was set: start again from here
      elsif Hours >= 1.0 / 60.0 then
         declare
            Wx  : constant Castle.Climate.Weather := Castle.Climate.Weather_At (Seed, Game_Clock);
            T   : constant Float := Castle.Climate.Temperature_At (Wx, Castle.Fields.Sample (W.Height.all, Cam.X, Cam.Y));
            Ev  : constant Float :=
              (if T <= 0.0 then 0.0
               else 2.0 * Float'Min (1.5, T / 20.0) * (1.0 - 0.6 * Wx.Cloud_Cover) * (1.0 - Float'Min (1.0, Wx.Rain)));
         begin
            Castle.Water.Dry_Out (Hours, Ev, (if T <= 0.0 then 0.0 else 1.0));
            Last_Dry := Game_Clock;
         end;
         for R of Castle.Water.Take_Dried loop
            Refresh_Texels (R.CX, R.CY);
         end loop;
      end if;
   end Dry_Water;

   procedure Forget_Surface (CX, CY : Integer) is
      K : constant Integer := Stack_Key (CX, CY);
   begin
      if Mirrors.Contains (K) then
         declare
            B : Block_Access := Mirrors (K);
         begin
            Free_Block (B);
         end;
         Mirrors.Delete (K);
      end if;
   end Forget_Surface;

   --  After the simulation ticks: every moving stack's new levels (the
   --  last ones become the previous) and its currents; a stack that has
   --  come to rest is settled (previous = current) and its generated
   --  currents put back.
   procedure Follow_Surface is
      use Castle.Render;
      use type Castle.Fields.Field_Access;
      Seen  : Mirror_Maps.Map;
      Gen_E : constant Castle.Fields.Field_Access := Castle.Currents.East;
      Gen_N : constant Castle.Fields.Field_Access := Castle.Currents.North;
   begin
      for R of Castle.Water.Awake_List loop
         if States (R.CX, R.CY) = Loaded then
            declare
               Live : Castle.Water.Surface_Grid;
               Have : Boolean;
               K    : constant Integer := Stack_Key (R.CX, R.CY);
               Old  : constant Block_Access := (if Mirrors.Contains (K) then Mirrors (K) else null);
               Tex  : Surface_Block;
               Cur  : Current_Block := (others => (others => (others => 0.0)));
            begin
               Castle.Water.Surface (R.CX, R.CY, Live, Have);
               if Have then
                  for X in 0 .. 31 loop
                     for Y in 0 .. 31 loop
                        Tex (Y, X) := (Prev  => (if Old /= null then Old (Y, X).Cur else Live (X, Y).Level),
                                       Cur   => Live (X, Y).Level,
                                       Floor => Live (X, Y).Floor,
                                       Air   => Castle.Falls.Air (R.CX * 32 + X, R.CY * 32 + Y));
                        Cur (Y / 4, X / 4, 0) := Cur (Y / 4, X / 4, 0) + Live (X, Y).Vx / 16.0;
                        Cur (Y / 4, X / 4, 1) := Cur (Y / 4, X / 4, 1) + Live (X, Y).Vy / 16.0;
                        --  awake source water: what is simulated is what it
                        --  does besides running as the river runs
                        if Live (X, Y).Source and then Gen_E /= null then
                           declare
                              K : constant Castle.Fields.Cell_Range :=
                                Castle.Fields.Idx (R.CX * 8 + X / 4, R.CY * 8 + Y / 4);
                           begin
                              Cur (Y / 4, X / 4, 0) := Cur (Y / 4, X / 4, 0) + Gen_E (K) / 16.0;
                              Cur (Y / 4, X / 4, 1) := Cur (Y / 4, X / 4, 1) + Gen_N (K) / 16.0;
                           end;
                        end if;
                     end loop;
                  end loop;
                  Set_Surface (R.CX * 32, R.CY * 32, Tex);
                  Set_Currents (R.CX * 8, R.CY * 8, Cur);
                  if Old = null then
                     Mirrors.Insert (K, new Surface_Block'(Tex));
                  else
                     Old.all := Tex;
                  end if;
                  Seen.Insert (K, null);
               end if;
            end;
         end if;
      end loop;
      declare
         Rested : Mirror_Maps.Map;
      begin
         for C in Mirrors.Iterate loop
            if not Seen.Contains (Mirror_Maps.Key (C)) then
               Rested.Insert (Mirror_Maps.Key (C), Mirror_Maps.Element (C));
            end if;
         end loop;
         for C in Rested.Iterate loop
            declare
               K  : constant Integer := Mirror_Maps.Key (C);
               B  : constant Block_Access := Mirror_Maps.Element (C);
               CX : constant Integer := K / 4096;
               CY : constant Integer := K mod 4096;
            begin
               if States (CX, CY) = Loaded then
                  for X in 0 .. 31 loop
                     for Y in 0 .. 31 loop
                        B (Y, X).Prev := B (Y, X).Cur;
                        B (Y, X).Air := Castle.Falls.Air (CX * 32 + X, CY * 32 + Y);
                     end loop;
                  end loop;
                  Set_Surface (CX * 32, CY * 32, B.all);
                  --  (asleep with its flow established it is still running
                  --  water: its last currents stay)
                  if not Castle.Water.Is_Running (CX, CY) then
                     Reset_Currents (CX, CY);
                  end if;
               end if;
               Forget_Surface (CX, CY);
            end;
         end loop;
      end;
      --  The sheets of falls over stacks that are not moving themselves (a
      --  fall landing in water asleep; the last of a fall that has stopped).
      for R of Castle.Falls.Take_Changed loop
         if not Seen.Contains (Stack_Key (R.CX, R.CY)) then
            Refresh_Texels (R.CX, R.CY);
         end if;
         --  (a sheet over a stack built without the cells to draw it with)
         if States (R.CX, R.CY) = Loaded and then Castle.Falls.Over (R.CX, R.CY)
           and then not Air_Wanted (R.CX, R.CY)
         then
            Air_Wanted (R.CX, R.CY) := True;
            Air_Builds := Air_Builds + 1;
            Remesh (R.CX, R.CY);
         end if;
      end loop;
   end Follow_Surface;

   --  The colony's ground stays loaded wherever the camera goes: the band
   --  works there whether anyone is looking or not.  Stacks within Colony_R
   --  of the stake's (its work radius and a margin for the way round
   --  things) are asked for like the view's and not let go while there is a
   --  colony (two stacks of slack, like the view).
   --  (Its reach is its work radius as a rule, and wider while the band
   --  looks further afield for what its camp takes, or has a path to lay
   --  further out: Castle.Colony.Ground_Reach_M.)
   --  (The herds' ways are looked for only on ground this keeps:
   --  Castle.Herds.Dry_Reach_M.  colony_check has the sum; change the 3
   --  here and run it.)
   --  (The colony's own ground: the same stacks the runner brings in, so that
   --  the two keep one colony.  It was 3 more than the reach, and the colony
   --  read whatever else the camera had loaded.)
   Colony_R_Most : Integer := 0;            --  the most it has been: no stack once the colony's is let go
   function Colony_R return Integer is
   begin
      Colony_R_Most := Integer'Max (Colony_R_Most, Integer (Castle.Colony.Ground_Reach_M / 8.0) + 5);
      return Colony_R_Most;
   end Colony_R;

   function Stake_Stack return Coord is
     ((Integer (Float'Floor (Castle.Colony.Stake.X / 8.0)), Integer (Float'Floor (Castle.Colony.Stake.Y / 8.0))));

   function Colony_Holds (Cx, Cy : Integer) return Boolean is
     (Castle.Colony.Has_Stake
      and then (Cx - Stake_Stack.CX) ** 2 + (Cy - Stake_Stack.CY) ** 2 <= (Colony_R + 2) ** 2);

   --  Every stack of the colony's ground in (the colony waits for it, so a
   --  bush is never read as bare, or a way as shut, for want of its blocks).
   function Colony_Ground_Ready return Boolean is
      S : constant Coord := Stake_Stack;
   begin
      for Dy in -Colony_R .. Colony_R loop
         for Dx in -Colony_R .. Colony_R loop
            if Dx * Dx + Dy * Dy <= Colony_R * Colony_R
              and then S.CX + Dx in 0 .. Chunks_XY - 1 and then S.CY + Dy in 0 .. Chunks_XY - 1
              and then States (S.CX + Dx, S.CY + Dy) /= Loaded
            then
               return False;
            end if;
         end loop;
      end loop;
      return True;
   end Colony_Ground_Ready;

   procedure Stream is
      Fcx  : constant Integer := Integer (Float'Floor (Cam.X / 8.0));
      Fcy  : constant Integer := Integer (Float'Floor (Cam.Y / 8.0));
      R    : constant Integer := Castle.Lod.Stack_Radius (View_M);
      Keep : constant Integer := (R + 2) ** 2;
      Res  : Castle.Streaming.Result_Access;
      Window_Moved : Boolean;
      Holds   : Natural := 0;                  --  results without a mesh taken this frame
      Hold_T0 : Time;
      Hold_Frame : Float := 0.0;               --  the main thread's milliseconds in holding, this frame

      --  (the debug build) Every loaded stack inside the surface texture's
      --  window holds its own slot of it.
      procedure Check_Surfaces is
      begin
         for I in 1 .. Active_N loop
            if States (Active (I).CX, Active (I).CY) = Loaded
              and then Castle.Render.In_Surface_Window (Active (I).CX, Active (I).CY)
              and then not Castle.Render.Owns_Surface (Active (I).CX, Active (I).CY)
            then
               raise Program_Error with "the water's surface: stack" & Active (I).CX'Image & Active (I).CY'Image
                 & " is loaded inside the window and its texels are not its own";
            end if;
         end loop;
      end Check_Surfaces;

      --  The stacks of the map in the order they are held: rings round the
      --  stack first looked at.
      procedure Order_Holds is
         N : Natural := 0;
         procedure Put (Dx, Dy : Integer) is
         begin
            if Fcx + Dx in 0 .. Chunks_XY - 1 and then Fcy + Dy in 0 .. Chunks_XY - 1 then
               N := N + 1;
               Hold_Order (N) := (Fcx + Dx, Fcy + Dy);
            end if;
         end Put;
      begin
         Hold_Order := new Coord_List;
         Put (0, 0);
         for Ring in 1 .. Chunks_XY - 1 loop
            for D in -Ring .. Ring loop                 --  the ring's two whole sides
               Put (D, -Ring);
               Put (D, Ring);
            end loop;
            for D in -Ring + 1 .. Ring - 1 loop         --  and what is left of the other two
               Put (-Ring, D);
               Put (Ring, D);
            end loop;
         end loop;
         pragma Assert (N = Hold_Order'Last);
      end Order_Holds;

      --  Ask for stacks that are not drawn and not held as they are now,
      --  without a mesh: up to Hold_Cap out at once.  The looking goes round
      --  the map for ever, fast while it finds any and slowly once a whole
      --  round has found none.
      procedure Hold_More is
         Total  : constant Natural := Chunks_XY * Chunks_XY;
         Budget : constant Natural := (if Hold_Since < Total then 4_096 else 256);
         Looked : Natural := 0;
      begin
         if Hold_Order = null then
            Order_Holds;
            Hold_Began := Clock;
         end if;
         while Holds_Out_N < Hold_Cap and then Looked < Budget loop
            Hold_At := Hold_At mod Total + 1;
            Looked := Looked + 1;
            Hold_Since := Natural'Min (Total, Hold_Since + 1);
            declare
               C : constant Coord := Hold_Order (Hold_At);
            begin
               if States (C.CX, C.CY) /= None then
                  if not Held (C.CX, C.CY) then
                     Hold_Since := 0;                  --  (the view's to bring in: not held yet)
                  end if;
               elsif not Hold_Out (C.CX, C.CY)
                 and then (not Held (C.CX, C.CY) or else Hold_Stale (C.CX, C.CY)
                           or else Held_Gen (C.CX, C.CY) /= Castle.Edits.Generation (C.CX, C.CY))
               then
                  Hold_Out (C.CX, C.CY) := True;
                  Holds_Out_N := Holds_Out_N + 1;
                  Hold_Since := 0;
                  Castle.Streaming.Request (C.CX, C.CY, 1.0E9 + Float (Hold_At),
                                            Castle.Water.View_Of (C.CX, C.CY), Castle.Water.Version (C.CX, C.CY),
                                            Mesh => False);
               elsif Hold_Out (C.CX, C.CY) then
                  Hold_Since := 0;
               end if;
            end;
         end loop;
         Hold_Whole := Hold_Since >= Total and then Holds_Out_N = 0;
         if Hold_Done < 0.0 and then Hold_Whole then
            Hold_Done := Float (To_Duration (Clock - Hold_Began));
         end if;
      end Hold_More;

      --  The blocks of a result for a stack that is not drawn (asked for
      --  without a mesh, or gone from the view while its mesh was made): kept
      --  if they are newer than what is held of it.  (A stack that is drawn
      --  has its own, kept by its mesh's results.)
      procedure Take_Blocks (R : Castle.Streaming.Result_Access) is
         T0 : constant Time := Clock;
      begin
         if Whole_Map and then States (R.CX, R.CY) = None
           and then (not Held (R.CX, R.CY) or else Hold_Stale (R.CX, R.CY) or else R.Gen > Held_Gen (R.CX, R.CY))
         then
            Castle.World_Blocks.Keep (R.CX, R.CY, R.Packed, R.Gen, R.Summary);
            Held_Gen (R.CX, R.CY) := R.Gen;
            Hold_Stale (R.CX, R.CY) := False;
            if not R.Meshed then
               Holds_Taken := Holds_Taken + 1;
               Hold_Ms := Hold_Ms + R.Millis;
            end if;
            Hold_Frame := Hold_Frame + Float (To_Duration (Clock - T0)) * 1000.0;
         end if;
      end Take_Blocks;

      --  The far view's tiles: those the workers have made taken in, those
      --  wanted asked for (the nearest first, the last level's before any
      --  other's), those out of their rings let go.
      procedure Far_Stream is
         use Castle.Lod;
         subtype Level is Castle.Lod.Level;
         R0    : constant Float := View_M;
         --  (how many the workers have in hand or waiting at once.  What the view
         --  asks goes before any of them in the workers' queue, so only a tile
         --  already begun keeps a mesh of the view waiting: 4 to 56 ms, a fifth
         --  of a second for the last level's)
         Cap   : constant Natural := Natural'Min (128, 4 * Workers);
         Now_S : Float;
         type Cand is record
            L, TX, TY : Integer := 0;
            Key       : Float := 0.0;
            Again     : Boolean := False;
         end record;
         Best  : array (1 .. 128) of Cand;
         Best_N  : Natural := 0;
         Missing : Boolean := False;
         Stale   : Boolean := False;       --  a tile that shows is to be made again for an edit, or is being

         procedure Offer (C : Cand) is
            Room : constant Integer := Cap - Far_Out;
            I    : Integer;
         begin
            if Room <= 0 then
               return;
            elsif Best_N < Room then
               Best_N := Best_N + 1;
            elsif C.Key >= Best (Best_N).Key then
               return;
            end if;
            I := Best_N;
            while I > 1 and then Best (I - 1).Key > C.Key loop
               Best (I) := Best (I - 1);
               I := I - 1;
            end loop;
            Best (I) := C;
         end Offer;
      begin
         if not Far_Started then
            Far_Began := Clock;
            Far_Started := True;
         end if;
         Now_S := Float (To_Duration (Clock - Far_Began));
         for K in 1 .. Far_Budget loop
            Castle.Streaming.Poll_Far (Res);
            exit when Res = null;
            Far_Out := Far_Out - 1;
            declare
               T : Far_Tile renames Far_Tiles (Res.Level, Res.CX, Res.CY);
            begin
               if T.State = Requested or else (T.State = Loaded and then T.Again) then
                  Castle.Render.Upload_Far (Res.Level, Res.CX, Res.CY, Res.M);
                  T.State := Loaded;
                  T.Again := False;
                  T.Built_At := Now_S;
                  Far_Made := Far_Made + 1;
                  Far_Ms := Far_Ms + Res.Millis;
               end if;
            end;
            Castle.Streaming.Free (Res);
         end loop;
         --  (every tile is looked at only when something can have changed: the
         --  focus has moved, a tile is missing or in hand, or a second has gone
         --  by, for those edited and waiting their turn)
         Far_Scan := Far_Scan + 1;
         if not (not Far_Whole or else Far_Scan - Far_Scanned >= 60
                 or else abs (Cam.X - Far_At_X) + abs (Cam.Y - Far_At_Y) > 2.0)
         then
            return;
         end if;
         Far_Scanned := Far_Scan;
         Far_At_X := Cam.X;
         Far_At_Y := Cam.Y;
         for L in Level loop
            declare
               Last  : constant Boolean := L = Level'Last;
               Side  : constant Float := Float (Tile_Stacks (L)) * 8.0;
               Outer : constant Float := Ring_Radius (R0, L);
               Inner : constant Float := Ring_Radius (R0, L - 1) * 2.0 ** (-Float (Castle.Render.Far_Fade));
            begin
               for TY in 0 .. Tiles (L) - 1 loop
                  for TX in 0 .. Tiles (L) - 1 loop
                     declare
                        T   : Far_Tile renames Far_Tiles (L, TX, TY);
                        X0  : constant Float := Float (TX) * Side;
                        Y0  : constant Float := Float (TY) * Side;
                        Nx  : constant Float := Float'Max (0.0, Float'Max (X0 - Cam.X, Cam.X - (X0 + Side)));
                        Ny  : constant Float := Float'Max (0.0, Float'Max (Y0 - Cam.Y, Cam.Y - (Y0 + Side)));
                        Fx  : constant Float := Float'Max (abs (X0 - Cam.X), abs (X0 + Side - Cam.X));
                        Fy  : constant Float := Float'Max (abs (Y0 - Cam.Y), abs (Y0 + Side - Cam.Y));
                        Dn2 : constant Float := Nx * Nx + Ny * Ny;
                        Df2 : constant Float := Fx * Fx + Fy * Fy;
                        Shows : constant Boolean := (Last or else Dn2 < Outer * Outer) and then Df2 > Inner * Inner;
                        --  (asked for a little before it shows, kept a little after)
                        Wanted : constant Boolean :=
                          Last or else (Dn2 < (Outer * 1.1) ** 2 and then Df2 > (Inner * 0.9) ** 2);
                        Keep   : constant Boolean :=
                          Last or else (Dn2 < (Outer * 1.3) ** 2 and then Df2 > (Inner * 0.75) ** 2);
                     begin
                        case T.State is
                           when None =>
                              if Wanted then
                                 Missing := True;
                                 --  (the nearest first; the last level's, which stand in for
                                 --  all the others, as if 300 m nearer)
                                 Offer ((L, TX, TY, (if Last then 0.0 else 300.0) + Sqrt (Dn2), False));
                              end if;
                           when Requested =>
                              if Keep then
                                 Missing := True;
                              else
                                 T.State := None;            --  (what comes of it is thrown away)
                              end if;
                           when Loaded =>
                              if not Keep then
                                 Castle.Render.Unload_Far (L, TX, TY);
                                 T := (others => <>);
                              elsif (T.Dirty or else T.Again) and then Shows then
                                 Stale := True;
                                 if not T.Again and then Now_S - T.Built_At > Far_Again_S (L) then
                                    Offer ((L, TX, TY, 1.0E5 + Sqrt (Dn2), True));
                                 end if;
                              end if;
                        end case;
                     end;
                  end loop;
               end loop;
            end;
         end loop;
         for I in 1 .. Best_N loop
            declare
               C : Cand renames Best (I);
               T : Far_Tile renames Far_Tiles (C.L, C.TX, C.TY);
            begin
               if C.Again then
                  T.Again := True;
               else
                  T.State := Requested;
               end if;
               T.Dirty := False;
               Castle.Streaming.Request_Far (C.L, C.TX, C.TY, 1.0E6 + C.Key);
               Far_Out := Far_Out + 1;
            end;
         end loop;
         Far_Whole := not Missing and then Far_Out = 0;
         Far_Fresh := Far_Whole and then not Stale;
         if Far_Whole and then Far_Done < 0.0 then
            Far_Done := Now_S;
         end if;
      end Far_Stream;

      procedure Ask (Cx, Cy : Integer) is
      begin
         if Cx in 0 .. Chunks_XY - 1 and then Cy in 0 .. Chunks_XY - 1
           and then States (Cx, Cy) = None
           and then Active_N < Max_Active
         then
            States (Cx, Cy) := Requested;
            Activate (Cx, Cy);
            Castle.Streaming.Wanted (Cx, Cy) := True;
            Castle.Streaming.Request (Cx, Cy, Float ((Cx - Fcx) ** 2 + (Cy - Fcy) ** 2),
                                      Castle.Water.View_Of (Cx, Cy), Castle.Water.Version (Cx, Cy));
            In_Flight := In_Flight + 1;
         end if;
      end Ask;
   begin
      --  The water's surface texture is a window round the stack looked at.
      --  A stack kept loaded outside the view (the colony's ground) that the
      --  window has come back to has its texels written again: its slot was
      --  another's, or hidden, while the camera was far off.
      Castle.Render.Set_Surface_Focus (Fcx, Fcy, Window_Moved);
      if Window_Moved then
         for I in 1 .. Active_N loop
            if States (Active (I).CX, Active (I).CY) = Loaded
              and then Castle.Render.In_Surface_Window (Active (I).CX, Active (I).CY)
              and then not Castle.Render.Owns_Surface (Active (I).CX, Active (I).CY)
            then
               Own_Texels (Active (I).CX, Active (I).CY);
            end if;
         end loop;
      end if;
      for Dy in -R .. R loop
         for Dx in -R .. R loop
            if Dx * Dx + Dy * Dy <= R * R then
               Ask (Fcx + Dx, Fcy + Dy);
            end if;
         end loop;
      end loop;
      if Castle.Colony.Has_Stake then
         declare
            S : constant Coord := Stake_Stack;
         begin
            for Dy in -Colony_R .. Colony_R loop
               for Dx in -Colony_R .. Colony_R loop
                  if Dx * Dx + Dy * Dy <= Colony_R * Colony_R then
                     Ask (S.CX + Dx, S.CY + Dy);
                  end if;
               end loop;
            end loop;
         end;
      end if;

      declare
         I : Positive := 1;
      begin
         while I <= Active_N loop
            declare
               C : constant Coord := Active (I);
            begin
               if (C.CX - Fcx) ** 2 + (C.CY - Fcy) ** 2 > Keep and then not Colony_Holds (C.CX, C.CY) then
                  if States (C.CX, C.CY) = Loaded then
                     Castle.Render.Unload (C.CX, C.CY);
                     Castle.Render.Hide_Surface (C.CX * 32, C.CY * 32);
                     Forget_Surface (C.CX, C.CY);
                     Air_Wanted (C.CX, C.CY) := False;
                     if not Whole_Map then              --  (held: its blocks stay, what was drawn of it goes)
                        Castle.World_Blocks.Drop (C.CX, C.CY);
                     end if;
                     Castle.Nav.Forget_Stack (C.CX, C.CY);
                  else
                     In_Flight := In_Flight - 1;
                  end if;
                  Castle.Streaming.Wanted (C.CX, C.CY) := False;
                  if Pending (C.CX, C.CY) then
                     Pending (C.CX, C.CY) := False;
                     Rebuilding := Rebuilding - 1;
                  end if;
                  States (C.CX, C.CY) := None;
                  Crown_Retry (C.CX, C.CY) := False;
                  Active (I) := Active (Active_N);     --  swap-remove
                  Active_N := Active_N - 1;
               else
                  I := I + 1;
               end if;
            end;
         end loop;
      end;

      --  What the view asked for, a frame's worth of meshes.
      for K in 1 .. Upload_Budget loop
         Castle.Streaming.Poll (Res, Meshed => True);
         exit when Res = null;
         Meshed := Meshed + 1;
         Worker_Ms := Worker_Ms + Res.Millis;
         if States (Res.CX, Res.CY) in Requested | Loaded then
            Show_Surface (Res.CX, Res.CY, Res.M, Res.Summary);
            Castle.Render.Upload (Res.CX, Res.CY, Res.M, Edited => Castle.Edits.Generation (Res.CX, Res.CY) > 0);
            Castle.World_Blocks.Keep (Res.CX, Res.CY, Res.Packed, Res.Gen, Res.Summary);
            Held_Gen (Res.CX, Res.CY) := Res.Gen;
            Hold_Stale (Res.CX, Res.CY) := False;
            if States (Res.CX, Res.CY) = Requested then
               States (Res.CX, Res.CY) := Loaded;
               In_Flight := In_Flight - 1;
            end if;
            if Pending (Res.CX, Res.CY) then
               Pending (Res.CX, Res.CY) := False;
               Rebuilding := Rebuilding - 1;
            end if;
            --  Edited again while it was being built: once more.
            if Res.Gen /= Castle.Edits.Generation (Res.CX, Res.CY)
              or else Res.Water_Ver /= Castle.Water.Version (Res.CX, Res.CY)
              or else Crown_Retry (Res.CX, Res.CY)
            then
               Crown_Retry (Res.CX, Res.CY) := False;
               Remesh (Res.CX, Res.CY);
            end if;
         else
            Take_Blocks (Res);                 --  (it left the view while its mesh was made)
         end if;
         Castle.Streaming.Free (Res);
      end loop;
      --  What is held and not drawn: until the frame has given it its share.
      while Whole_Map and then Holds < Hold_Budget and then Hold_Frame < Hold_Frame_Ms loop
         Castle.Streaming.Poll (Res, Meshed => False);
         exit when Res = null;
         Holds := Holds + 1;
         Hold_Out (Res.CX, Res.CY) := False;
         Holds_Out_N := Holds_Out_N - 1;
         Take_Blocks (Res);
         Castle.Streaming.Free (Res);
      end loop;
      if Far_On then
         Far_Stream;
      end if;
      if Whole_Map then
         Hold_T0 := Clock;
         Hold_More;
         Hold_Frame := Hold_Frame + Float (To_Duration (Clock - Hold_T0)) * 1000.0;
         Hold_Main_Ms := Hold_Main_Ms + Hold_Frame;
         Hold_Main_Max := Float'Max (Hold_Main_Max, Hold_Frame);
      end if;
      pragma Debug (Check_Surfaces);
   end Stream;

   --  What the process holds, by the kernel's count (--mem).
   procedure Put_Mem is
      F : Ada.Text_IO.File_Type;
   begin
      Ada.Text_IO.Open (F, Ada.Text_IO.In_File, "/proc/self/status");
      while not Ada.Text_IO.End_Of_File (F) loop
         declare
            L : constant String := Ada.Text_IO.Get_Line (F);
         begin
            if L'Length > 6 and then (L (L'First .. L'First + 5) = "VmRSS:" or else L (L'First .. L'First + 5) = "VmHWM:")
            then
               Put_Line ("mem: " & L);
            end if;
         end;
      end loop;
      Ada.Text_IO.Close (F);
   exception
      when others =>
         Put_Line ("mem: /proc/self/status could not be read");
   end Put_Mem;

   function Img (F : Float; Decimals : Natural := 1) return String is
      Scale : constant Integer := 10 ** Decimals;
      V     : constant Integer := Integer (abs F * Float (Scale));
      Whole : constant String := Integer'Image (V / Scale);
      Frac  : constant String := Integer'Image (V mod Scale + Scale);
   begin
      return (if F < 0.0 and then V > 0 then "-" else "")
        & Whole (Whole'First + 1 .. Whole'Last)
        & (if Decimals > 0 then "." & Frac (Frac'First + 2 .. Frac'Last) else "");
   end Img;

   Now_Weather : Castle.Climate.Weather;
   Now_Mist    : Float := 0.0;               --  as last drawn
   Now_Moon    : Float := 0.5;               --  the moon's phase, as last drawn

   --  "Winter 7, 14:30, -6 C, snow, 32 cm on the ground"
   function Date_Text return String is
      use Castle.Climate;
      D  : constant Float := Day_Of_Year (Game_Clock);
      H  : constant Float := Hour_Of_Day (Game_Clock);
      Hh : constant Integer := Integer (Float'Floor (H));
      Mm : constant Integer := Integer (Float'Floor ((H - Float (Hh)) * 6.0)) * 10;
      Sky : constant String :=
        (if Now_Weather.Snow > 0.05 then "snow"
         elsif Now_Weather.Rain > 0.05 then "rain"
         elsif Now_Weather.Cloud_Cover > 0.7 then "overcast"
         elsif Now_Weather.Cloud_Cover > 0.35 then "cloudy" else "clear")
        & (if Now_Mist > 0.5 then ", thick mist" elsif Now_Mist > 0.15 then ", mist" else "")
        & (if Now_Moon in 0.46 .. 0.54 then ", full moon" elsif Now_Moon < 0.04 or else Now_Moon > 0.96
           then ", new moon" else "");
      function Two (V : Integer) return String is
        (if V < 10 then "0" & Img (Float (V), 0) else Img (Float (V), 0));
   begin
      return Season'Image (Season_Of (D)) & Day_Of_Season (D)'Image & ", " & Two (Hh) & ":" & Two (Mm)
        & ", " & Img (Now_Weather.Temperature, 0) & " C, " & Sky
        & (if Climate.Snow (1) > 0.01 then ", " & Img (Climate.Snow (1) * 100.0, 0) & " cm snow" else "");
   end Date_Text;


   --  How much water each scripted box holds: the stretch holding its bottom row.
   --  The live water in one line, for a scripted run's log: what is out of
   --  the rivers and lakes (columns wet that are not source water, and how
   --  much), and how far source water stands from its level.
   procedure Report_Water is
      Out_Cols, Low_Cols : Natural := 0;
      Out_Sum            : Long_Long_Integer := 0;
      Deepest, Highest   : Integer := 0;
      At_X, At_Y         : Integer := 0;
      U                  : constant := Castle.Water.Unit;
   begin
      for CX in 0 .. Chunks_XY - 1 loop
         for CY in 0 .. Chunks_XY - 1 loop
            if Castle.Water.Is_Simulated (CX, CY) then
               for X in CX * 32 .. CX * 32 + 31 loop
                  for Y in CY * 32 .. CY * 32 + 31 loop
                     if Castle.Water.Rest_Level (X, Y) = 0 then
                        if Castle.Water.Depth (X, Y) > 0 then
                           Out_Cols := Out_Cols + 1;
                           Out_Sum := Out_Sum + Long_Long_Integer (Castle.Water.Depth (X, Y));
                        end if;
                     else
                        declare
                           D : constant Integer := Castle.Water.Drop (X, Y);
                        begin
                           if D > U / 64 then
                              Low_Cols := Low_Cols + 1;
                           end if;
                           if D > Deepest then
                              Deepest := D;
                              At_X := X;
                              At_Y := Y;
                           end if;
                           Highest := Integer'Max (Highest, -D);
                        end;
                     end if;
                  end loop;
               end loop;
            end if;
         end loop;
      end loop;
      Put_Line ("water out of its sources:" & Out_Cols'Image & " columns, "
                & Img (Float (Out_Sum) / Float (U) / 64.0, 2) & " m^3; source water below its level:"
                & Low_Cols'Image & " columns, at most " & Img (Float (Deepest) / Float (U) * 0.25, 2) & " m"
                & (if Deepest > 0 then " (at " & Img (Float (At_X) * 0.25, 1) & ", " & Img (Float (At_Y) * 0.25, 1) & ")"
                   else "")
                & ", over it at most " & Img (Float (Highest) / Float (U) * 0.25, 2) & " m");
   end Report_Water;

   procedure Report_Boxes is
   begin
      for B in 1 .. Dig_Count loop
         declare
            Sum, Cols : Long_Long_Integer := 0;
         begin
            for X in Box (B, 1) .. Box (B, 4) loop
               for Y in Box (B, 2) .. Box (B, 5) loop
                  if Castle.Water.Depth_At (X, Y, Box (B, 3)) >= 0 then
                     Sum := Sum + Long_Long_Integer (Castle.Water.Depth_At (X, Y, Box (B, 3)));
                     Cols := Cols + 1;
                  end if;
               end loop;
            end loop;
            if Cols > 0 then
               Put_Line ("water in dug box" & B'Image & ": "
                         & Img (Float (Sum) / Float (Cols) / Float (Castle.Water.Unit) * 0.25, 2)
                         & " m deep on average, over" & Long_Long_Integer'Image (Cols) & " columns");
            end if;
         end;
      end loop;
   end Report_Boxes;

   --  One line on the colony, for the log: enough to see a save come back.
   --  When the colony is waiting for its ground: how many of its stacks
   --  are not in yet, and what they are waiting on.
   function Ground_Wait return String is
      S : constant Coord := Stake_Stack;
      Asked, Never : Natural := 0;
      First : Coord := (0, 0);
   begin
      if Colony_Ground_Ready then
         return "";
      end if;
      for Dy in -Colony_R .. Colony_R loop
         for Dx in -Colony_R .. Colony_R loop
            if Dx * Dx + Dy * Dy <= Colony_R * Colony_R
              and then S.CX + Dx in 0 .. Chunks_XY - 1 and then S.CY + Dy in 0 .. Chunks_XY - 1
              and then States (S.CX + Dx, S.CY + Dy) /= Loaded
            then
               if States (S.CX + Dx, S.CY + Dy) = Requested then
                  Asked := Asked + 1;
               else
                  Never := Never + 1;
               end if;
               if Asked + Never = 1 then
                  First := (S.CX + Dx, S.CY + Dy);
               end if;
            end if;
         end loop;
      end loop;
      return "; waiting for its ground:" & Asked'Image & " stacks asked for," & Never'Image
        & " not asked (first" & First.CX'Image & "," & First.CY'Image & "), in flight" & In_Flight'Image
        & ", queued" & Castle.Streaming.Queued'Image;
   end Ground_Wait;


   --  A loaded save can be paused before the terrain has streamed in.
   --  Reading progress against empty columns also caches an empty job
   --  for the first frame. Report before the first live step instead.
   Load_Report_Pending : Boolean := False;
   procedure Report_Colony is
   begin
      Castle.Scenario.Put_Report (Ground_Wait);
   end Report_Colony;

   --  One line on the band's food (--log-hours).
   procedure Food_Line is
   begin
      Put_Line (Castle.Scenario.Food_Line (Long_Float (Game_Clock)));
   end Food_Line;

   procedure Do_Save (Path : String) is
      Err : Unbounded_String;
   begin
      Report_Colony;
      declare
         Data : constant Castle.Colony.Bytes := Castle.Colony.Save;
         Blob : Castle.Saves.Blob_Access :=
           (if Castle.Colony.Has_Stake then new Castle.Saves.Blob'(Castle.Saves.Blob (Data)) else null);
         procedure Free is new Ada.Unchecked_Deallocation (Castle.Saves.Blob, Castle.Saves.Blob_Access);
      begin
         Castle.Saves.Save
           (Path, (Seed => Seed, Clock => Long_Float (Game_Clock), Climate => Climate,
                   Cam_X => Cam.T_X, Cam_Y => Cam.T_Y, Cam_Yaw => Cam.T_Yaw,
                   Cam_Pitch => Cam.T_Pitch, Cam_Dist => Cam.T_Dist, Colony => Blob), Err);
         Free (Blob);
      end;
      if Err = Null_Unbounded_String then
         Put_Line ("saved " & Path & " (" & Img (Float (Castle.Edits.Count), 0) & " edits,"
                   & Castle.Water.Simulated_Count'Image & " stacks of live water)");
      else
         Put_Line ("save failed: " & To_String (Err));
      end if;
   end Do_Save;

   --  Restore a save made from this world; Snap puts the camera there at
   --  once instead of gliding.
   procedure Do_Load (Path : String; Snap : Boolean := False) is
      Err  : Unbounded_String;
      Made : U64;
      S    : Castle.Saves.Snapshot;
   begin
      Castle.Saves.Peek (Path, Made, Err);
      if Err = Null_Unbounded_String and then Interfaces."/=" (Made, Seed) then
         Err := To_Unbounded_String ("that save is of world" & Made'Image & "; start it with --load " & Path);
      end if;
      if Err = Null_Unbounded_String then
         Castle.Saves.Load (Path, S, Err);
      end if;
      if Err /= Null_Unbounded_String then
         Put_Line ("load failed: " & To_String (Err));
         return;
      end if;
      Game_Clock := Castle.Climate.Game_Hours (S.Clock) + Long_Float (Clock_Add);
      Climate := S.Climate;
      Castle.Snow_Trails.Footsteps.Restart;
      --  the colony as it was (after the edits it made, which came back with them)
      if S.Colony /= null then
         declare
            Ok : Boolean;
         begin
            Previous_Turns := (others => <>);
            Castle.Colony.Load (Castle.Colony.Bytes (S.Colony.all), Ok);
            if not Ok then
               Put_Line ("the colony in that save could not be read");
            end if;
         end;
      else
         Castle.Colony.Reset;
      end if;
      Beds := [others => [others => <>]];
      Bed_Zones := 0;
      Update_Beds;
      Castle.Serfs.Clear;
      Serf_Of := [others => 0];
      Castle.Cutaway.Clear;                  --  (every roof whole: the houses are the other game's)
      Castle.Cloth.Free_All;                 --  (the cloaks begin again with the serfs: none is where it lay in the other game)
      Cloak_Cloth := [others => 0];
      Cloak_State := [others => Not_Yet];
      Cloak_Still := [others => 0];
      Castle.Animals.Clear;
      Castle.Deer_Sight.Clear;
      Deer_Anim := [others => 0];
      Horse_Anim := [others => 0];
      Drawn_By := [others => 0];
      Stable_Leaf_Open := [others => -1.0];      --  (the stable's leaf: at what is wanted, the first frame)
      Cam.T_X := S.Cam_X;  Cam.T_Y := S.Cam_Y;
      Cam.T_Yaw := S.Cam_Yaw;  Cam.T_Pitch := S.Cam_Pitch;  Cam.T_Dist := S.Cam_Dist;
      if Snap then
         Cam.X := S.Cam_X;  Cam.Y := S.Cam_Y;  Cam.Yaw := S.Cam_Yaw;
         Cam.Pitch := S.Cam_Pitch;  Cam.Dist := S.Cam_Dist;  Cam.Held := S.Cam_Dist;
         Cam.Held_Pitch := S.Cam_Pitch;
      end if;
      Castle.World_Blocks.Note_All_Edited;
      --  (what is held and not drawn was made with the edits there were: all of it again)
      for CX in Hold_Stale'Range (1) loop
         for CY in Hold_Stale'Range (2) loop
            Hold_Stale (CX, CY) := States (CX, CY) = None and then Held (CX, CY);
         end loop;
      end loop;
      Hold_Since := 0;
      Hold_Whole := False;
      --  (and every tile of the far view was made with the edits there were: again, at once)
      for T of Far_Tiles.all loop
         if T.State /= None then
            T.Dirty := True;
            T.Built_At := -1.0E6;
         end if;
      end loop;
      Colony_R_Most := 0;                  --  (the colony's ground begins again with the colony that was loaded)
      Castle.Falls.Reset;                  --  (the loaded water finds its flows again, and its falls with them)
      for I in 1 .. Active_N loop
         Remesh (Active (I).CX, Active (I).CY);
      end loop;
      Put_Line ("loaded " & Path & " (" & Img (Float (Castle.Edits.Count), 0) & " edits,"
                & Castle.Water.Simulated_Count'Image & " stacks of live water)");
      Load_Report_Pending := Castle.Colony.Has_Stake;
   end Do_Load;

   T0, T1      : Time;
   Fw, Fh      : int := 0;
   Frame       : Natural := 0;
   Last, Now   : double;
   Title_Clock : double := 0.0;
   Title_Frames : Natural := 0;
   Fill_Done   : Float := -1.0;
   Started     : double;

   --  CPU time is the loop's own work, excluding the wait inside
   --  Swap_Buffers, so vsync doesn't hide it.
   Frame_Start  : Time;
   Cpu_Ms       : Float;
   Win_Cpu_Sum, Win_Cpu_Max, Win_Gpu_Sum : Float := 0.0;
   Run_Frames   : Natural := 0;               --  after the view filled
   Run_Cpu_Sum, Run_Cpu_Max, Run_Gpu_Sum : Float := 0.0;
   Held_Frames  : Natural := 0;               --  after the whole map was held
   Held_Cpu_Sum, Held_Gpu_Sum, Held_Gpu_Max : Float := 0.0;
   Laps     : array (1 .. 7) of Float := [others => 0.0];   --  --hitch: milliseconds each part of the frame took
   Lap_From : Time := Clock;
   procedure Lap (K : Positive) is
      T : constant Time := Clock;
   begin
      Laps (K) := Float (To_Duration (T - Lap_From)) * 1000.0;
      Lap_From := T;
   end Lap;

   --  Where a point of the world is on the screen (pixels), as the camera
   --  stands; Seen False behind the eye.
   procedure Screen_Of (P : Vec3; X, Y : out Float; Seen : out Boolean) is
      E      : constant Vec3 := Castle.Camera.Eye (Cam);
      Fwd    : constant Vec3 := Normalize (Castle.Camera.Target (Cam) - E);
      Right  : constant Vec3 := Normalize (Cross (Fwd, (0.0, 0.0, 1.0)));
      Up     : constant Vec3 := Cross (Right, Fwd);
      Ty     : constant Float := Tan (Fov_Y / 2.0);
      Aspect : constant Float := (if Fw > 0 and then Fh > 0 then Float (Fw) / Float (Fh) else 1.0);
      V      : constant Vec3 := P - E;
      Z      : constant Float := Dot (V, Fwd);
   begin
      Seen := Z > 0.2;
      X := 0.0;
      Y := 0.0;
      if Seen then
         X := (Dot (V, Right) / (Z * Ty * Aspect) + 1.0) * 0.5 * Float (Fw);
         Y := (1.0 - Dot (V, Up) / (Z * Ty)) * 0.5 * Float (Fh);
      end if;
   end Screen_Of;

   --  The pointer this frame: the mouse's, or the script's (--pointer),
   --  which glides to where it is aimed and clicks when it is told to.
   procedure Read_Pointer is
   begin
      if Await_Mouse and then
        (Castle.Input.Cursor_X /= Rest_X or else Castle.Input.Cursor_Y /= Rest_Y
         or else Castle.Input.Clicked or else Castle.Input.Right_Clicked
         or else Castle.Input.Wheel /= 0.0 or else Castle.Input.Pressed (Castle.Input.Quit))
      then
         Script_N := 0;
         Await_Mouse := False;
      end if;
      if Script_N = 0 then
         Ptr_X := (if Mouse_Set then Mouse_PX else (Castle.Input.Cursor_X + 1.0) * 0.5 * Float (Fw));
         Ptr_Y := (if Mouse_Set then Mouse_PY else (1.0 - Castle.Input.Cursor_Y) * 0.5 * Float (Fh));
         Ptr_Click := Castle.Input.Clicked;
         Ptr_RClick := Castle.Input.Right_Clicked;
         Ptr_Held := Castle.Input.Left_Held;
         Ptr_Wheel := Castle.Input.Wheel;
         Ptr_Esc := Castle.Input.Pressed (Castle.Input.Quit);
         return;
      end if;
      Ptr_Click := False;
      Ptr_RClick := False;
      Ptr_Held := False;
      Ptr_Wheel := 0.0;
      Ptr_Esc := False;
      --  (and, in a game no option founds a colony in or loads one into, from when the view has filled:
      --  the founding itself can be pointed at and clicked)
      if (Castle.Colony.Has_Stake and then Colony_Ground_Ready)
        or else (not Castle.Colony.Has_Stake and then Fill_Done >= 0.0 and then not Scn.Stake
                 and then Load_Path = Null_Unbounded_String)
      then
         Script_Frame := Script_Frame + 1;
         while Script_At <= Script_N and then Script (Script_At).Frame <= Script_Frame loop
            declare
               E : Script_Event renames Script (Script_At);
            begin
               case E.Kind is
                  when Move      => Aim := At_Pixel;  Aim_X := E.A;  Aim_Y := E.B;
                  when Rel       => Aim := At_Pixel;  Aim_X := Tgt_X + E.A;  Aim_Y := Tgt_Y + E.B;
                  when To_Member => Aim := At_Member;  Aim_I := Natural (E.A);
                  when To_Deer   => Aim := At_Deer;  Aim_I := Natural (E.A);
                  when To_Ground => Aim := At_Ground;  Aim_X := E.A;  Aim_Y := E.B;
                  when Click     => Ptr_Click := True;  Ptr_Held := True;
                  when RClick    => Ptr_RClick := True;
                  when Wheel     => Ptr_Wheel := E.A;
                  when Esc       => Ptr_Esc := True;
                  when Tool      =>
                     Tools.Mode := Castle.HUD.Tool_Mode'Val (Integer (E.A));
                     Tools.Zone_Started := False;
                  when Hand_Over =>
                     --  The last scripted event. Keep its aim until the
                     --  player takes over, including Esc to cancel.
                     Rest_X := Castle.Input.Cursor_X;
                     Rest_Y := Castle.Input.Cursor_Y;
                     Await_Mouse := True;
                     Script_At := Script_N;
                  when Eye_On    =>            --  (follow I: the eye follows member I, as its menu's "follow" has it; 0: nobody)
                     Tools.Follow := Natural (E.A);
                  when Turn_Held =>            --  (turn N: what is held to be put down turned to way N, 0 .. 7: east,
                     Tools.Way := Natural (E.A) mod 8;   --  north-east, north ...; as the Z and X keys turn it)
                     Tools.Rows := Natural (E.A) mod 3;  --  (and a housing pull's rows: this side, the other, both)
               end case;
            end;
            Script_At := Script_At + 1;
         end loop;
      end if;
      declare
         Seen : Boolean := True;
         X, Y : Float := 0.0;
      begin
         case Aim is
            when At_Pixel =>
               X := Aim_X;
               Y := Aim_Y;
            when At_Member =>
               if Aim_I in 1 .. Castle.Colony.Members then
                  Screen_Of (Castle.Colony.Where (Aim_I)
                             + (0.0, 0.0, (if Castle.Colony."=" (Castle.Colony.Doing (Aim_I), Castle.Colony.Sleeping)
                                           then 0.2 else 1.0)), X, Y, Seen);
               else
                  Seen := False;
               end if;
            when At_Deer =>
               if Aim_I > 0 and then Castle.Deer_Sight.Present (Aim_I) then
                  Screen_Of (Castle.Deer_Sight.Read (Aim_I, Castle.Colony.Blend).Feet + (0.0, 0.0, 0.7), X, Y, Seen);
               else
                  Seen := False;
               end if;
            when At_Ground =>
               declare
                  Z : constant Float := Castle.Nav.Surface_Z (Aim_X, Aim_Y);
               begin
                  Screen_Of ((Aim_X, Aim_Y, (if Z >= 0.0 then Z else Cam.Z)), X, Y, Seen);
               end;
         end case;
         if Seen then
            Tgt_X := X;
            Tgt_Y := Y;
         end if;
         if abs (Tgt_X - Ptr_X) + abs (Tgt_Y - Ptr_Y) < 2.0 then
            Ptr_X := Tgt_X;
            Ptr_Y := Tgt_Y;
         else
            Ptr_X := Ptr_X + (Tgt_X - Ptr_X) * 0.25;
            Ptr_Y := Ptr_Y + (Tgt_Y - Ptr_Y) * 0.25;
         end if;
      end;
   end Read_Pointer;

   --  People and deer for the pointer's ray, where they are drawn (a body
   --  eases after its colony position; a sleeper lies the way it faced).
   function Drawn_Person (I : Positive) return Castle.Pick.Capsule is
      S : constant Natural := (if I in Serf_Of'Range then Serf_Of (I) else 0);
   begin
      if S = 0 then
         return Castle.Pick.Colony_Person (I);
      end if;
      declare
         P : Vec3 := Castle.Serfs.Where (S);
         H : constant Float := Castle.Colony.Genome_Of (I).Height;
         Unused_Yaw : Float := 0.0;
      begin
         --  (within a house drawn turned: where it is drawn; its heading is the turned one already)
         if I in Turned_In'Range and then Turned_In (I) > 0 then
            Through_Turn (Turned_In (I), P, Unused_Yaw, Turned_Part (I));
         end if;
         case Castle.Colony.Doing (I) is
            when Castle.Colony.Sleeping =>
               --  (as the colony lays it, its feet toward what it lies by: the way a body faced
               --  when it last walked is nothing to go by in a save just loaded, where the pointer
               --  found a sleeper only at its feet; in a house drawn turned, through its turn)
               declare
                  C : Castle.Pick.Capsule := Castle.Pick.Colony_Person (I);
               begin
                  if I in Turned_In'Range and then Turned_In (I) > 0 then
                     Through_Turn (Turned_In (I), C.A, Unused_Yaw, Turned_Part (I));
                     Through_Turn (Turned_In (I), C.B, Unused_Yaw, Turned_Part (I));
                  end if;
                  return C;
               end;
            when Castle.Colony.Dead =>
               return Castle.Pick.Lying (P, Castle.Serfs.Heading (S), H);
            when Castle.Colony.Eating_Seated =>
               return Castle.Pick.Standing (P, 0.75 * H);
            when others =>
               return Castle.Pick.Standing (P, H);
         end case;
      end;
   end Drawn_Person;

   function Drawn_Deer (K : Positive) return Castle.Pick.Capsule is
      C : Castle.Pick.Capsule := Castle.Pick.Herd_Deer (K);
   begin
      if K in Deer_Anim'Range and then Deer_Anim (K) > 0 then
         declare
            Off : constant Vec3 :=
              Castle.Animals.Where (Deer_Anim (K)) - Castle.Deer_Sight.Read (K, Castle.Colony.Blend).Feet;
         begin
            C.A := C.A + Off;
            C.B := C.B + Off;
         end;
      end if;
      return C;
   end Drawn_Deer;

   --  What the pointer is on (or the open menu is about), marked on the
   --  ground: a ring round a person or a deer, a zone's borders.
   procedure Show_Pointed is
      use Castle.Pick;
      T   : constant Thing := (if Castle.HUD.Menu_Open then Castle.HUD.Menu_On else Under);
      Col : constant Castle.Marks.Colour := (1.0, 0.92, 0.6, 0.9);

      procedure Ring (C : Capsule) is
         Mid : constant Vec3 := (C.A + C.B) * 0.5;
         Dx  : constant Float := C.B.X - C.A.X;
         Dy  : constant Float := C.B.Y - C.A.Y;
         R   : constant Float := Float'Max (0.55, 0.5 * Sqrt (Dx * Dx + Dy * Dy) + 0.4);
         Z   : constant Float := Float'Min (C.A.Z, C.B.Z) - C.R + 0.06;
         N   : constant := 14;
      begin
         for K in 0 .. N - 1 loop
            declare
               A0 : constant Float := 2.0 * Ada.Numerics.Pi * Float (K) / Float (N);
               A1 : constant Float := 2.0 * Ada.Numerics.Pi * Float (K + 1) / Float (N);
            begin
               Castle.Marks.Strip ((Mid.X + R * Cos (A0), Mid.Y + R * Sin (A0), Z),
                                   (Mid.X + R * Cos (A1), Mid.Y + R * Sin (A1), Z), 0.1, Col);
            end;
         end loop;
      end Ring;
   begin
      case T.Kind is
         when A_Person =>
            if T.Index in 1 .. Castle.Colony.Members then
               Ring (Drawn_Person (T.Index));
            end if;
         when A_Deer =>
            if T.Index > 0 and then Castle.Deer_Sight.Present (T.Index) then
               Ring (Drawn_Deer (T.Index));
            end if;
         when A_Zone =>
            if T.Index in 1 .. Castle.Colony.Zone_Count then
               Castle.Zone_Marks.Show_Zone (T.Index, Castle.Zone_Marks.Pointed);
            end if;
         when A_House =>
            if T.Index in 1 .. Castle.Colony.House_Count then
               declare
                  V : constant Castle.Colony.House_View := Castle.Colony.House_At (T.Index);
               begin
                  Castle.Zone_Marks.Show_Lot (V.Drawn, V.Corner (1).Z + 0.05, Castle.Zone_Marks.Pointed.Edge, 0.12, V.Bay);
               end;
            end if;
         when A_Cart =>
            if T.Index in 1 .. Castle.Colony.Cart_Count and then Castle.Colony.Cart_Of (T.Index).Here then
               declare
                  C  : constant Castle.Colony.Cart_View := Castle.Colony.Cart_Of (T.Index);
                  Hl : constant Float := 0.125 * Float (Castle.Colony.Cart_Long_B) + 0.35;
                  Hw : constant Float := 0.125 * Float (Castle.Colony.Cart_Wide_B) + 0.35;
                  Hx : constant Float := (if C.Along_X or else C.Slant /= 0 then Hl else Hw);
                  Hy : constant Float := (if C.Along_X or else C.Slant /= 0 then Hw else Hl);
                  --  (a bed set down aslant: its outline turned with it, an eighth of a turn)
                  Ca : constant Float := (if C.Slant = 0 then 1.0 else 0.707_106_78);
                  Sa : constant Float := Float (C.Slant) * 0.707_106_78;
                  function Q (A, S : Float) return Vec3 is
                    (C.At_P.X + A * Ca - S * Sa, C.At_P.Y + A * Sa + S * Ca, C.At_P.Z);
               begin
                  Castle.Zone_Marks.Show_Lot
                    ([Q (-Hx, -Hy), Q (Hx, -Hy), Q (Hx, Hy), Q (-Hx, Hy)],
                     C.At_P.Z + 0.05, Castle.Zone_Marks.Pointed.Edge, 0.12);
               end;
            end if;
         when A_Block | Nothing =>
            null;
      end case;
   end Show_Pointed;

begin
   Parse;
   if Load_Path /= Null_Unbounded_String then
      declare
         Err : Unbounded_String;
      begin
         Castle.Saves.Peek (To_String (Load_Path), Seed, Err);
         if Err /= Null_Unbounded_String then
            Put_Line ("load failed: " & To_String (Err));
            return;
         end if;
      end;
   end if;

   --  A player choosing the founding site gets the whole retinue.
   --  Preserve the original party for scripted sites and explicit bands.
   if not Scn.Stake and then Load_Path = Null_Unbounded_String
     and then (for all K in 1 .. Argument_Count => Argument (K) /= "--band")
   then
      Scn.Households := True;
   end if;
   if Scn.Households and then not Day_Set then
      Start_Day := Castle.Colony.Retinue_Day;
   end if;
   Castle.Actions.Set_Arrivals (Scn.Band, Castle.Hash.Derive (Seed, 7), Scn.Households);
   Castle.Colony.Set_Skills (Scn.Skills);      --  --no-skills holds for a stake raised by hand too (a save has its own)
   Castle.Colony.Set_Demand_Chain (Scn.Demand);   --  and --no-demand
   Castle.Pick.Set_Shapes (Drawn_Person'Unrestricted_Access, Drawn_Deer'Unrestricted_Access);

   T0 := Clock;
   Castle.Worldgen.Create (Seed, W, Report => False);
   Castle.Herds.Open_World (W, Scn.World_Deer and not Scn.Deer_Scatter and not Scn.Herds_Anywhere);
   Castle.Water.Set_Ground (Castle.World_Blocks.Ground'Access);
   Castle.Falls.Set_Ground (Castle.World_Blocks.Ground'Access);
   Castle.Nav.Set_Source (Castle.World_Blocks.Ground'Access, Material_At'Unrestricted_Access,
                          Castle.World_Blocks.Ground_Version'Access,
                          Castle.World_Blocks.Changes_Since'Access);
   Castle.Colony.Set_World (Castle.World_Blocks.Block_At'Access, Colony_Write'Unrestricted_Access,
                            Castle.World_Blocks.Ground_Version'Access, Frame_Write'Unrestricted_Access,
                            Weather_Seed => Seed, Land => W);
   Castle.Colony.Set_Trees (Colony_Tree'Unrestricted_Access, Colony_Tree_Shape'Unrestricted_Access);
   T1 := Clock;
   Put_Line ("world" & Seed'Image & " created in "
             & Img (Float (To_Duration (T1 - T0))) & " s");

   Win := Castle.Platform.Open ("Castle", Width, Height, Fixed => Float_Window);
   Swap_Interval (if Vsync then 1 else 0);
   Castle.Input.Attach (Win);
   --  a scripted run (--frames, --record) takes no input: its window can take
   --  the focus on a desktop, and keys meant for something else (Space
   --  pauses) would steer it
   Castle.Input.Ignore (Frames > 0 or else Record_N > 0);
   --  What the player set last time.  A scripted run takes none of it
   --  unless it names the file, so a shot or a recording does not depend
   --  on whose machine made it.
   if Settings_Given or else (Frames = 0 and then Record_N = 0) then
      Castle.Settings.Load (To_String (Settings_Path));
      if not UI_Given and then Castle.Settings.Has ("ui_scale") then
         UI_Scale := Castle.Settings.Get ("ui_scale", 0.0);
         if UI_Scale > 0.0 then
            Put_Line ("interface scale " & Img (Castle.UI.Nearest_Scale (UI_Scale), 2)
                      & " (" & To_String (Settings_Path) & ")");
         end if;
      end if;
   end if;
   Castle.Currents.Build (W);
   Castle.Water.Set_Supply (River_Supply'Unrestricted_Access);
   Castle.Water.Set_Recharge (Source_Refill'Unrestricted_Access);
   Castle.Water.Set_Seep (Seep_Rate'Unrestricted_Access);
   Castle.Water.Set_Leak (True);
   Last_Dry := Game_Clock;
   Castle.Render.Set_Water_Reach (View_M);
   Castle.Render.Init (W, Arena_Quads, Samples => MSAA);
   Castle.Props.Set_Texel_Seed (W.Seed);     --  (a covering's roof is painted with the land's own texels of thatch)
   Castle.UI.Init;
   Castle.Render.Set_Flow_Debug (Flow_Debug);
   Castle.Render.Set_Water_Steps (Water_Steps);
   Put_Line ("OpenGL " & Castle.Platform.GL_Version & " on " & Castle.Platform.GL_Renderer
             & (if Castle.Render.MSAA_Samples > 0
                then "," & Castle.Render.MSAA_Samples'Image & "x MSAA" else ", no MSAA"));
   Castle.Render.Far_View := Far_On;
   if Far_On then
      Castle.Render.Far_Plane := 4_800.0;     --  (the map's far corner from an eye 450 m off its focus, and room)
   end if;
   Castle.Streaming.Start (W, Workers);
   Castle.Camera.Reset (Cam, Start_X, Start_Y, W);
   Cam.Aim_Height := Aim_Height;
   Game_Clock := Long_Float (Start_Day) * 24.0 + Long_Float (Start_Hour);
   Castle.Climate.Start (Climate, W.Seed, Game_Clock);
   if Cam_Set then
      Cam.Yaw := Cam_Yaw;     Cam.T_Yaw := Cam_Yaw;
      Cam.Pitch := Cam_Pitch; Cam.T_Pitch := Cam_Pitch;
      Cam.Dist := Cam_Dist;   Cam.T_Dist := Cam_Dist;
      Cam.Held := Cam_Dist;
      Cam.Held_Pitch := Cam_Pitch;
   end if;
   if Load_Path /= Null_Unbounded_String then
      Do_Load (To_String (Load_Path), Snap => True);
      --  a view asked for on the command line stands, whatever the save was looking at
      if At_Set then
         Cam.X := Start_X;  Cam.T_X := Start_X;
         Cam.Y := Start_Y;  Cam.T_Y := Start_Y;
      end if;
      if Cam_Set then
         Cam.Yaw := Cam_Yaw;     Cam.T_Yaw := Cam_Yaw;
         Cam.Pitch := Cam_Pitch; Cam.T_Pitch := Cam_Pitch;
         Cam.Dist := Cam_Dist;   Cam.T_Dist := Cam_Dist;
         Cam.Held := Cam_Dist;
         Cam.Held_Pitch := Cam_Pitch;
      end if;
   end if;
   if Dig_Set and then not Dig_Late then
      for B in 1 .. Dig_Count loop
         Edit_Box (Box (B, 1), Box (B, 2), Box (B, 3), Box (B, 4), Box (B, 5), Box (B, 6), Air, Force => True);
      end loop;
      Put_Line ("dug out the --dig box:" & Castle.Edits.Count'Image & " edits");
   end if;
   Put_Line ("streaming" & Workers'Image & " workers, view radius " & Img (View_M, 0) & " m");

   Last := Get_Time;
   Started := Last;
   while Window_Should_Close (Win) = 0 loop
      Frame_Start := Clock;
      Lap_From := Frame_Start;
      Laps := [others => 0.0];
      Poll_Events;
      Castle.Input.Update (Win);
      Now := Get_Time;

      --  The interface takes the cursor first: a click on a panel is not a
      --  click on the world, and the wheel over one is the panel's (a list
      --  scrolls), not the camera's.  (Sizes are last frame's; they rarely
      --  change.)
      Read_Pointer;
      Castle.UI.Begin_Frame (Natural (Fw), Natural (Fh), Ptr_X, Ptr_Y, Ptr_Click, UI_Scale,
                             Wheel => Ptr_Wheel, Mouse_Held => Ptr_Held,
                             Seconds => (if Record_N > 0 then 1.0 / 30.0 else Float'Min (0.1, Float (Now - Last))));
      if Castle.UI.Wants_Mouse then
         Castle.Input.Drop_Wheel;
      end if;
      --  the interface a step smaller or larger (from the next frame), and remembered
      if Castle.Input.Pressed (Castle.Input.UI_Smaller) or else Castle.Input.Pressed (Castle.Input.UI_Larger) then
         declare
            To : constant Float :=
              Castle.UI.Next_Scale (Castle.UI.Scale, Larger => Castle.Input.Pressed (Castle.Input.UI_Larger));
            Own : constant Boolean := To = Castle.UI.Auto_Scale (Natural (Fh));
            Ok  : Boolean;
         begin
            UI_Scale := (if Own then 0.0 else To);        --  the window's own: it follows the window again
            Castle.HUD.Say (Tools, "Interface scale " & Img (To, 2)
                            & (if Own then " (the window's own)" else "") & ": F10 smaller, F11 larger");
            Castle.Settings.Set ("ui_scale", UI_Scale);
            Castle.Settings.Save (To_String (Settings_Path), Ok);
         end;
      end if;
      if Castle.Input.Pressed (Castle.Input.Show_Help)   then Show.Help   := not Show.Help;   end if;
      if Castle.Input.Pressed (Castle.Input.Show_Survey) then Show.Survey := not Show.Survey; end if;
      if Castle.Input.Pressed (Castle.Input.Show_Debug)  then Show.Debug  := not Show.Debug;  end if;
      if Castle.Input.Pressed (Castle.Input.Show_Routes) then Show_Routes := not Show_Routes; end if;
      if Castle.Input.Pressed (Castle.Input.Show_Nav)    then Show_Map := not Show_Map;       end if;
      if Castle.Input.Pressed (Castle.Input.Show_Wells)  then Show_Wells := not Show_Wells;   end if;
      if Castle.Input.Pressed (Castle.Input.Show_Band)   then Show.Band := not Show.Band;     end if;
      --  (John, 2026-11-13: "the H k toggle through, dynamic transparency, full trasnparency, or no
      --  transparency"; said in a note, since the first and the last look alike until something is pointed at)
      if Castle.Input.Pressed (Castle.Input.Open_Roofs)  then
         case Castle.Cutaway.Viewing is
            when Castle.Cutaway.Dynamic =>
               Castle.Cutaway.Set_View (Castle.Cutaway.Full);
               Castle.HUD.Say (Tools, "Roofs and walls: every house open");
            when Castle.Cutaway.Full =>
               Castle.Cutaway.Set_View (Castle.Cutaway.None);
               Castle.HUD.Say (Tools, "Roofs and walls: all whole");
            when Castle.Cutaway.None =>
               Castle.Cutaway.Set_View (Castle.Cutaway.Dynamic);
               Castle.HUD.Say (Tools, "Roofs and walls: open where you look and point");
         end case;
      end if;
      --  the advisor's word, simulated (the storehouse asked for on the second
      --  morning): said in a note when it changes
      if Castle.Colony.Storehouse_Note_Key /= Store_Note_Seen then
         Store_Note_Seen := Castle.Colony.Storehouse_Note_Key;
         if Castle.Colony.Storehouse_Note /= "" then
            Castle.HUD.Say (Tools, Castle.Colony.Storehouse_Note);
         end if;
      end if;
      if Castle.Input.Pressed (Castle.Input.Pause_Game) then
         if Tools.Speed = 0 then
            Tools.Speed := Last_Speed;
         else
            Tools.Speed := 0;
         end if;
      end if;
      --  (what is held to be put down, turned an eighth: Z to the left, X to the right)
      if Castle.Input.Pressed (Castle.Input.Turn_Held_Left) then
         Tools.Way := (Tools.Way + 1) mod 8;
         Tools.Rows := (Tools.Rows + 1) mod 3;      --  (a housing pull's rows: this side, the other, both)
      end if;
      if Castle.Input.Pressed (Castle.Input.Turn_Held_Right) then
         Tools.Way := (Tools.Way + 7) mod 8;
         Tools.Rows := (Tools.Rows + 2) mod 3;
      end if;
      if Castle.Input.Pressed (Castle.Input.Speed_1) then Tools.Speed := 1; end if;
      if Castle.Input.Pressed (Castle.Input.Speed_2) then Tools.Speed := 2; end if;
      if Castle.Input.Pressed (Castle.Input.Speed_3) then Tools.Speed := 3; end if;
      if Tools.Speed > 0 then
         Last_Speed := Tools.Speed;
      end if;
      if Castle.Input.Pressed (Castle.Input.Hide_HUD)    then Show.Visible := not Show.Visible; end if;
      Castle.Camera.Update (Cam, W, Float'Min (0.1, Float (Now - Last)));
      Follow_Roofs;                          --  (before the pointer's ray: it goes through what is cleared)

      --  Editing: the block under the cursor.  A click digs out the brush
      --  box round it; with Ctrl held it fills the box in front of the face
      --  pointed at.
      declare
         use Castle.Input;
         Aspect : constant Float :=
           (if Fw > 0 and then Fh > 0 then Float (Fw) / Float (Fh) else Float (Width) / Float (Height));
         E      : constant Vec3 := Castle.Camera.Eye (Cam);
         Fwd    : constant Vec3 := Normalize (Castle.Camera.Target (Cam) - E);
         Right  : constant Vec3 := Normalize (Cross (Fwd, (0.0, 0.0, 1.0)));
         Up     : constant Vec3 := Cross (Right, Fwd);
         Ty     : constant Float := Tan (Fov_Y / 2.0);
         Pnt_X  : constant Float := (if Fw > 0 then 2.0 * Ptr_X / Float (Fw) - 1.0 else 0.0);
         Pnt_Y  : constant Float := (if Fh > 0 then 1.0 - 2.0 * Ptr_Y / Float (Fh) else 0.0);
         Ray    : constant Vec3 :=
           Normalize (Fwd + Right * (Pnt_X * Ty * Aspect) + Up * (Pnt_Y * Ty));
         Place  : constant Boolean := Held (Place_Mode) or else Tools.Place;
         On_UI  : constant Boolean := Castle.UI.Wants_Mouse;
         H      : constant Castle.World_Blocks.Hit :=
           (if On_UI then (others => <>) else Castle.World_Blocks.Cast (E, Ray, 700.0));
         World_Click : Boolean;      --  the left click is the world's: not a panel's, nor one that closed a menu
      begin
         if Pressed (Brush_Size) then
            Brush := (case Brush is when 1 => 4, when 4 => 8, when others => 1);
         end if;
         if Pressed (Next_Material) then
            Pick := Pick mod Palette'Length + 1;
         end if;
         Cursor_Hit := H;
         --  What the ray points at: a person, a deer, a zone, else the block;
         --  six pixels of slack, so someone far off can be pointed at, and
         --  whoever it was on a moment ago kept while the ray is still on
         --  them.  From above there is no limit of reach.
         Under := (if On_UI then (others => <>)
                   else Castle.Pick.Look (E, Ray, H, Slack => 12.0 * Ty / Float (Integer'Max (1, Integer (Fh))),
                                          Keep => Under, Cast => Castle.World_Blocks.Cast'Access));
         --  (a house drawn turned: the block the ray walked into is not what is seen there, and is
         --  not the cursor's to show, dig or build on)
         if Under.Turned then
            Cursor_Hit := (others => <>);
         end if;
         --  Where the pointer's ray landed, for the roofs it clears next frame
         --  (Follow_Roofs).  On the interface, or with a menu open, the last
         --  place stands: a roof does not close over what its menu is about.
         if not On_UI and then not Castle.HUD.Menu_Open then
            Point_Has := H.Found;
            if H.Found then
               --  (on a house drawn turned, or where one stands and is not drawn: what is seen there)
               Point_To := (if Under.Turned and then Under.Kind in Castle.Pick.A_House | Castle.Pick.A_Zone
                            then Under.Point + Ray * 0.3 else E + Ray * (H.Dist + 0.3));
            end if;
         end if;
         Castle.HUD.Point (Under, Ptr_X, Ptr_Y, Ptr_Click, Ptr_RClick, Tools, World_Click);
         if Tools.Mode = Castle.HUD.Edit then
            Tools.Path_Started := False;    --  the colony's tools put down: nothing half drawn
            Tools.Zone_Started := False;
         end if;
         if H.Found then
            declare
               Tx : constant Integer := Integer'Max (0, (if Place then H.X + H.Nx else H.X));
               Ty2 : constant Integer := Integer'Max (0, (if Place then H.Y + H.Ny else H.Y));
               Tz : constant Integer := Integer'Max (0, (if Place then H.Z + H.Nz else H.Z));
               X0 : constant Integer := Tx - Tx mod Brush;
               Y0 : constant Integer := Ty2 - Ty2 mod Brush;
               Z0 : constant Integer := Tz - Tz mod Brush;
            begin
               if Tools.Mode /= Castle.HUD.Edit then
                  Castle.Render.Set_Outline ((0.0, 0.0, 0.0), (0.0, 0.0, 0.0), False);
                  if World_Click then
                     --  (on a house drawn turned, or where one stands and is not drawn: where the ray
                     --  meets what is seen)
                     Castle.HUD.Ground_Click ((if Under.Turned then Under.Point else Ground_Point (H)), Tools);
                  end if;
               elsif Under.Kind in Castle.Pick.A_Person | Castle.Pick.A_Deer or else Castle.HUD.Menu_Open
                 or else Under.Turned
               then
                  --  pointing at someone, or a menu up: no brush box, and a click digs nothing
                  --  (nor on a house drawn turned: its blocks are not where they are drawn)
                  Castle.Render.Set_Outline ((0.0, 0.0, 0.0), (0.0, 0.0, 0.0), False);
               else
                  Castle.Render.Set_Outline
                    ((Float (X0) * 0.25, Float (Y0) * 0.25, Float (Z0) * 0.25),
                     (Float (X0 + Brush) * 0.25, Float (Y0 + Brush) * 0.25, Float (Z0 + Brush) * 0.25), True);
                  if World_Click then
                     Edit_Box (X0, Y0, Z0, X0 + Brush - 1, Y0 + Brush - 1, Z0 + Brush - 1,
                               (if Place then Palette (Pick) else Air));
                  end if;
               end if;
            end;
         else
            Castle.Render.Set_Outline ((0.0, 0.0, 0.0), (0.0, 0.0, 0.0), False);
         end if;
         if Pressed (Quick_Save) then
            Do_Save (Quick_Path);
         end if;
         if Pressed (Quick_Load) then
            Do_Load (Quick_Path);
         end if;
      end;
      if Record_N > 0 then
         Castle.Render.Set_Outline ((0.0, 0.0, 0.0), (0.0, 0.0, 0.0), False);   --  no edit box in recordings
      end if;
      --  The game clock, the climate it drives, and how the world looks.
      declare
         use Castle.Climate;
         use Castle.Input;
         Dt     : constant Long_Float := Long_Float (Float'Min (0.1, Float (Now - Last)));
         Before : constant Game_Hours := Game_Clock;
      begin
         --  one step for the sky, the colony and the serfs alike, so they keep together
         Step_Seconds := (if Record_N > 0 then 1.0 / 30.0 else Float (Dt));
         --  (--drawn-still: drawn time holds still, so that two builds' pictures
         --  of one view can be compared pixel by pixel)
         if not Drawn_Still then
            Flame_T := Flame_T + Step_Seconds;
            if Flame_T > 3_600.0 then
               Flame_T := Flame_T - 3_600.0;
            end if;
            Sky_T := Sky_T + Long_Float (Step_Seconds);
         end if;
         Game_Clock := Game_Clock + Long_Float (Step_Seconds) * Time_Scale * Long_Float (Tools.Speed);
         if Held (Time_Forward) then Game_Clock := Game_Clock + 3.0 * Dt;  end if;
         if Held (Time_Back)    then Game_Clock := Game_Clock - 3.0 * Dt;  end if;
         if Held (Day_Forward)  then Game_Clock := Game_Clock + 48.0 * Dt; end if;
         if Held (Day_Back)     then Game_Clock := Game_Clock - 48.0 * Dt; end if;
         if Game_Clock < Before or else Game_Clock - Climate.T > 30.0 * 24.0 then
            Castle.Snow_Trails.Footsteps.Restart;
            Start (Climate, W.Seed, Game_Clock);     --  went back, or far ahead: replay the month before
         else
            Advance (Climate, W.Seed, Game_Clock);
         end if;

         declare
            Wx  : Weather := Weather_At (W.Seed, Game_Clock);
            D   : constant Float := Day_Of_Year (Game_Clock);
            F   : constant String := To_String (Forced);
            L   : Castle.Render.Look;
         begin
            if F = "clear" then
               Wx := (Wx with delta Cloud_Cover => 0.1, Rain => 0.0, Snow => 0.0);
            elsif F = "cloudy" then
               Wx := (Wx with delta Cloud_Cover => 0.7, Rain => 0.0, Snow => 0.0);
            elsif F = "rain" then
               Wx := (Wx with delta Cloud_Cover => 0.95, Rain => 0.8, Snow => 0.0);
            elsif F = "snow" then
               Wx := (Wx with delta Cloud_Cover => 0.95, Rain => 0.0, Snow => 0.8);
            elsif F = "storm" then
               Wx := (Wx with delta Cloud_Cover => 1.0, Rain => (if Wx.Temperature > 1.0 then 1.0 else 0.0),
                                    Snow => (if Wx.Temperature > 1.0 then 0.0 else 1.0));
            elsif F'Length > 6 and then F (F'First .. F'First + 5) = "cover:" then
               Wx := (Wx with delta Cloud_Cover => Float'Value (F (F'First + 6 .. F'Last)));
            end if;
            L := (Day         => D,
                  Hour        => (if Light_Hour >= 0.0 then Light_Hour else Hour_Of_Day (Game_Clock)),
                  Cloud_Cover => Wx.Cloud_Cover,
                  Rain        => Wx.Rain,
                  Snowfall    => Wx.Snow,
                  Wind_X      => Wx.Wind_X,
                  Wind_Y      => Wx.Wind_Y,
                  Snow_Lo     => (if Forced_Snow >= 0.0 then Forced_Snow else Climate.Snow (1)),
                  Snow_Mid    => (if Forced_Snow >= 0.0 then Forced_Snow else Climate.Snow (2)),
                  Snow_Hi     => (if Forced_Snow >= 0.0 then Forced_Snow else Climate.Snow (3)),
                  Ice         => Climate.Ice,
                  --  (the ground is wet as soon as rain falls on it: the climate's own
                  --  count of it, which dries with the sun, takes an hour or two to fill)
                  Wet         => (if Forced_Wet >= 0.0 then Forced_Wet
                                  else Float'Max (Climate.Wet, Float'Min (1.0, 1.3 * Wx.Rain))),
                  Mist        => (if Forced_Mist >= 0.0 then Forced_Mist
                                  elsif F'Length > 0 then 0.0     --  a forced sky is as it is asked for
                                  else Mist (W.Seed, Game_Clock, Wx, Climate)),
                  Moon        => (if Forced_Moon >= 0.0 then Forced_Moon else Moon_Phase (Game_Clock)),
                  Moon_Per_Day => (if Forced_Moon >= 0.0 then 0.0 else 1.0 / Float (Moon_Days)),
                  Leaf_Turn   => Leaf_Turn (D),
                  Leaf_Fall   => Leaf_Fall (D),
                  Grass_Dry   => Grass_Dry (D),
                  Seconds     => Float (Sky_T));
            Castle.Render.Set_Look (L);
            Now_Weather := Wx;
            Now_Mist := (if Castle.Render.Mists then L.Mist else 0.0);
            Now_Moon := L.Moon;
            Wind_Now := (Wx.Wind_X, Wx.Wind_Y, 0.0);
         end;
      end;
      Frame_Seconds := Float (Now - Last);   --  before Last moves on: the water clock needs it too
      Last := Now;
      --  Esc cancels what is on the go (a menu, a path line or a stockpile
      --  half drawn); with nothing to cancel it quits (never from a script).
      if Ptr_Esc and then not Castle.HUD.Cancel (Tools) and then Script_N = 0 then
         Set_Window_Should_Close (Win, 1);
      end if;

      Lap (1);
      Stream;
      Lap (2);
      if In_Flight = 0 and then Fill_Done < 0.0 then
         Fill_Done := Float (Now - Started);
      end if;

      --  People, once the ground under them is loaded.
      if In_Flight = 0 and then not Serfs_Out and then (Lineup_N > 0 or else Walk_N > 0 or else Deer_N > 0
                                                        or else Deer_Walk_N > 0 or else Horses_N > 0)
      then
         declare
            Eye    : constant Vec3 := Castle.Camera.Eye (Cam);
            Winter : constant Boolean := Force_Winter
              or else Castle.Climate."=" (Castle.Climate.Season_Of (Castle.Climate.Day_Of_Year (Game_Clock)), Castle.Climate.Winter);
         begin
            if Lineup_N > 0 then
               Castle.Serfs.Spawn_Lineup
                 (Lineup_N, (Cam.X, Cam.Y, Cam.Z), Heading_Of (Eye - (Cam.X, Cam.Y, Cam.Z), 0.0) + Lineup_Turn,
                  Seed, Winter, Each_Turned => Lineup_Each);
            end if;
            for K in 1 .. Walk_N loop
               Castle.Serfs.Spawn_Walker
                 ((Walks (K, 1), Walks (K, 2), Cam.Z), (Walks (K, 3), Walks (K, 4), Cam.Z),
                  Castle.Hash.Derive (Seed, U64 (100 + K)),
                  Castle.Bodies.Job_Kind'Val (K mod 6), Winter);
            end loop;
            --  deer: a row across the view, facing the camera's right, every class in turn
            declare
               Fc : constant Float := Heading_Of (Eye - (Cam.X, Cam.Y, Cam.Z), 0.0);
               Across : constant Vec3 := (-Sin (Fc), Cos (Fc), 0.0);
            begin
               for K in 1 .. Deer_N loop
                  declare
                     C : constant Castle.Deer.Class := Castle.Deer.Class'Val ((K - 1) mod 4);
                     P : constant Vec3 := (Cam.X, Cam.Y, Cam.Z) + Across * ((Float (K) - Float (Deer_N + 1) / 2.0) * 1.8);
                     A : constant Natural := Castle.Animals.Spawn (C, P, Fc + 1.5708, Castle.Hash.Derive (Seed, U64 (300 + K)),
                                                                   Winter);
                  begin
                     if A > 0 then
                        Castle.Animals.Drive (A, P, (case K mod 3 is when 0 => Castle.Deer.Graze,
                                                                       when 1 => Castle.Deer.Idle,
                                                                       when others => Castle.Deer.Alert));
                     end if;
                  end;
               end loop;
            end;
            --  horses: a row behind, facing along it, every coat in turn
            declare
               Fc : constant Float := Heading_Of (Eye - (Cam.X, Cam.Y, Cam.Z), 0.0);
               Across : constant Vec3 := (-Sin (Fc), Cos (Fc), 0.0);
               Back   : constant Vec3 := (-Cos (Fc), -Sin (Fc), 0.0);
            begin
               for K in 1 .. Horses_N loop
                  declare
                     C : constant Castle.Horses.Coat := Castle.Horses.Coat'Val ((K - 1) mod 4);
                     P : constant Vec3 := (Cam.X, Cam.Y, Cam.Z) + Back * Horses_Back
                                          + Across * ((Float (K) - Float (Horses_N + 1) / 2.0) * 3.2);
                     A : constant Natural := Castle.Animals.Spawn_Horse (C, P, Fc + 1.5708,
                                                                         Castle.Hash.Derive (Seed, U64 (500 + K)), Winter);
                  begin
                     if A > 0 then
                        Castle.Animals.Drive (A, P, (case K mod 3 is when 0 => Castle.Deer.Graze,
                                                                       when 1 => Castle.Deer.Idle,
                                                                       when others => Castle.Deer.Alert));
                     end if;
                  end;
               end loop;
            end;
            for K in 1 .. Deer_Walk_N loop
               Castle.Animals.Spawn_Walker
                 (Castle.Deer.Class'Val ((K - 1) mod 4 + (if K = 1 then 1 else 0)),
                  (Deer_Walks (K, 1), Deer_Walks (K, 2), Cam.Z), (Deer_Walks (K, 3), Deer_Walks (K, 4), Cam.Z),
                  Deer_Walks (K, 5), Castle.Hash.Derive (Seed, U64 (400 + K)), Winter);
            end loop;
            Serfs_Out := True;
            Castle.Serfs.Plan_Walkers;
            Put_Line ("serfs:" & Castle.Serfs.Count'Image);
            for K in 1 .. Castle.Serfs.Count loop
               Put_Line ("  " & Castle.Serfs.Describe (K));
               if K > Castle.Serfs.Count - Walk_N then
                  Put_Line ("    route: " & Castle.Serfs.Route_Summary (K));
               end if;
            end loop;
         end;
      end if;
      --  The colony: set up from the command line once the ground is in, a
      --  step of its clock at the game's speed, and its members shown.
      --  (the colony's own ground, which it reads nothing beyond, whatever else is loaded)
      Castle.Colony.Set_Ground_Stacks (Colony_R);
      if In_Flight = 0 and then Scn.Stake and then not Colony_Scripted then
         Colony_Scripted := True;
         Script_Colony;
      end if;
      if Castle.Colony.Has_Stake and then Colony_Ground_Ready then
         if Load_Report_Pending then
            Load_Report_Pending := False;
            Report_Colony;
         end if;
         Lap (3);
         Castle.Colony.Fishing.Set_Ice (Climate.Ice);
         if Castle.Snow_Trails.Renderer.Enabled then
            Castle.Snow_Trails.Footsteps.Set_Snow
              (if Forced_Snow >= 0.0 then [others => Forced_Snow] else Climate.Snow);
            if Castle.Snow_Trails.Snowy then
               Castle.Snow_Trails.Focus_On (Cam.T_X, Cam.T_Y);
            end if;
         end if;
         Castle.Colony.Advance
           (Step_Seconds * Float (Tools.Speed), Long_Float (Game_Clock),
            After_Tick => (if Castle.Snow_Trails.Snowy then Castle.Snow_Trails.Footsteps.Step'Access else null));
         Lap (4);
         Flush_Colony_Edits;
         Lap (5);
         if Castle.Colony.Deaths > Deaths_Told then
            for I in 1 .. Castle.Colony.Members loop
               if Castle.Colony.Dead (I) and then not Told_Dead (I) then
                  Told_Dead (I) := True;
                  Put_Line (Castle.Colony.Name_Of (I) & " has died of hunger");
               end if;
            end loop;
            Deaths_Told := Castle.Colony.Deaths;
         end if;
         if Log_Hours > 0.0
           and then Long_Float'Floor (Game_Clock / Long_Float (Log_Hours)) /= Logged_At
         then
            Logged_At := Long_Float'Floor (Game_Clock / Long_Float (Log_Hours));
            Food_Line;
         end if;
         Show_Members;
         Show_Deer;
         Show_Horses;
         if Tools.Follow in 1 .. Castle.Colony.Members then
            declare
               P : constant Vec3 := Castle.Colony.Where (Tools.Follow);
            begin
               Cam.T_X := P.X;
               Cam.T_Y := P.Y;
               if Record_N > 0 then
                  Cam.X := P.X;
                  Cam.Y := P.Y;
               end if;
            end;
         end if;
      end if;
      if not Castle.Colony.Has_Stake and then Castle.Herds.World_Deer then
         Show_Deer;
      end if;
      if Serfs_Out and then Lineup_Posed and then Lineup_N > 0 and then not Castle.Colony.Has_Stake then
         if Lineup_Stack > 0 then
            Lineup_Time := Lineup_Time + Step_Seconds * Float (Tools.Speed);
            Lineup_Time := Lineup_Time - 3.0 * Float'Floor (Lineup_Time / 3.0);
         end if;
         --  the row at work where it stands, at something three metres in front of each
         for I in 1 .. Natural'Min (Lineup_N, Castle.Serfs.Count) loop
            declare
               P : constant Vec3 := Castle.Serfs.Where (I);
            begin
               Castle.Serfs.Drive (I, P, Lineup_Does, Lineup_Spot (I),
                                   Log => Lineup_Carries in Log | Sheaf | Sack | Ladder | Deer,
                                   Buckets => Lineup_Carries = Buckets, Across => Lineup_Carries = Deer,
                                   Shoulder => Lineup_Carries in Log | Sheaf | Sack | Ladder,
                                   Grip_Half => Grip_Half (Lineup_Carries),
                                   Bowl => Lineup_Carries = Bowl,
                                   Tools => (Issued => Lineup_Stack > 0, others => <>));
               if Lineup_Stack > 0 then
                  Castle.Serfs.Work_At_Pile
                    (I, (if Lineup_Straw > 0 then Lineup_Ties (Lineup_Bed (I)).Moving
                         else Castle.Piles.Place (Lineup_Bed (I), Castle.Piles.Logs, Lineup_Stack)),
                     Lineup_Phase, Stowing => Lineup_Time >= 1.5,
                     Share => (if Lineup_Straw > 0 then Hand_Share (Lineup_Straw) else 1.0));
               end if;
            end;
         end loop;
      end if;
      if Serfs_Out or else Castle.Colony.Has_Stake or else Castle.Deer_Sight.Last > 0 then
         Castle.Serfs.Update (Step_Seconds * Float (Tools.Speed),
                              Castle.Camera.Eye (Cam));
         Castle.Animals.Update (Step_Seconds * Float (Tools.Speed));
         Show_Riders (Tack => False);
         if Follow_Deer and then Castle.Animals.Count > 0 then
            declare
               P : constant Vec3 := Castle.Animals.Where (1);
            begin
               Cam.T_X := P.X;
               Cam.T_Y := P.Y;
               if Record_N > 0 then
                  Cam.X := P.X;
                  Cam.Y := P.Y;
               end if;
            end;
         end if;
         if Follow and then Castle.Serfs.Count > 0 then
            declare
               P : constant Vec3 := Castle.Serfs.Where (1);
            begin
               Cam.T_X := P.X;
               Cam.T_Y := P.Y;
               if Record_N > 0 then
                  Cam.X := P.X;              --  locked, so frames a thirtieth apart stay steady
                  Cam.Y := P.Y;
               end if;
            end;
         end if;
      end if;
      if Castle.Colony.Has_Stake then
         Attach_Leads;
      end if;
      Castle.Serfs.Submit;
      Castle.Animals.Submit;
      Show_Riders (Tack => True);
      Castle.Marks.Begin_Frame;
      if Show_Routes then
         Castle.Serfs.Submit_Routes;
      end if;
      if Lineup_Posed and then not Castle.Colony.Has_Stake then
         Show_Lineup_Things;
         --  (a row put to sleep, to be looked at: each under its cloak)
         for I in 1 .. Natural'Min (Lineup_N, Castle.Serfs.Count) loop
            if Castle.Serfs."=" (Lineup_Does, Castle.Serfs.Sleep) and then Castle.Serfs.Lies (I) > 0.6 then
               Spread_Cloak (I);
            end if;
         end loop;
      end if;
      Castle.Render.Clear_Lights;
      if Castle.Colony.Has_Camp and then Camp_Alight then
         Castle.Render.Add_Light (Castle.Fire.Light_At (Castle.Colony.Camp, Camp_Heat, Flame_T),
                                  Castle.Fire.Light_Strength (Camp_Heat, Flame_T));
      end if;
      --  (and a light to each lumber yard's campfire that burns)
      for Z in 1 .. Castle.Colony.Zone_Count loop
         declare
            F : constant Castle.Colony.Yard_Fire_View := Castle.Colony.Yard_Fire (Z);
            T : constant Float := Flame_T + 7.3 * Float (Z);
         begin
            if Yard_Alight (F) then
               Castle.Render.Add_Light (Castle.Fire.Light_At (F.Spot, Yard_Flame * F.Heat, T),
                                        Castle.Fire.Light_Strength (Yard_Flame * F.Heat, T));
            end if;
         end;
      end loop;
      if Castle.Colony.Has_Stake then
         if Castle.HUD.Zones_Shown (Tools) then   --  (in the zoning state alone: Castle.Actions.Designate)
            Show_Zones;
         end if;
         Show_Fishing;
         Show_Stockpiles;
         Show_Cart;
         Show_Manger (Castle.Colony.Manger);
         Show_Manger (Castle.Colony.Manger_At (Castle.Colony.Spare_Stable));
         Show_Manger (Castle.Colony.Manger_At (Castle.Colony.Leaving_Stable));
         for Z in 1 .. Castle.Colony.Zone_Count loop
            Show_Compost (Z);
         end loop;
         Show_Turns;
         Show_Doors;
         Show_Yard_Pieces;
         Show_Beds;
         Show_Cloaks;
         if Castle.Colony.Has_Camp then
            Show_Camp;
         end if;
         Show_Yard_Fires;
      end if;
      --  --lights N: fires scattered round where the view began, the nearer
      --  the more (a spiral, each about seven metres from the next), to see
      --  and to cost many lights at once; the first twelve are drawn as fires.
      for I in 1 .. Test_Lights loop
         declare
            R   : constant Float := 4.0 * Sqrt (Float (I));
            A   : constant Float := 2.399_963 * Float (I);
            X   : constant Float := Start_X + R * Cos (A);
            Y   : constant Float := Start_Y + R * Sin (A);
            Bed : constant Vec3 := (X, Y, Castle.Fields.Sample (W.Height.all, X, Y) + 0.05);
            T   : constant Float := Flame_T + 7.3 * Float (I);
         begin
            if I <= 12 then
               Castle.Fire.Show (Bed, 1.0, T, Wind_Now);
            end if;
            Castle.Render.Add_Light (Castle.Fire.Light_At (Bed, 1.0, T), Castle.Fire.Light_Strength (1.0, T));
         end;
      end loop;
      if Castle.Colony.Has_Stake then
         if Show_Routes then
            Show_Member_Routes;
         end if;
      end if;
      Show_Tool_Preview;
      Show_Pointed;
      if Show_Map then
         Show_Walking_Map;
      end if;
      if Show_Wells then
         Show_Well_Map;
      end if;
      --  A dense crop may use the last figure slots. Leave the
      --  player's construction and route previews intact.
      if Castle.Colony.Has_Stake and then Castle.Colony.Farm_Strips then
         Show_Fields;
      end if;
      --  Optional detail uses only the space left after people,
      --  construction, tool previews and crops. Keep a paused view
      --  still, and recover the same flight from a saved clock.
      if Birds_On then
         declare
            Hour : constant Float := (if Light_Hour >= 0.0 then Light_Hour else Castle.Climate.Hour_Of_Day (Game_Clock));
            Light_Clock : constant Long_Float := Long_Float'Floor (Game_Clock / 24.0) * 24.0 + Long_Float (Hour);
         begin
            Castle.Birds.Submit
              (W, Castle.Camera.Eye (Cam), Game_Clock * 60.0,
               Castle.Climate.Sun_Height (Light_Clock));
         end;
      end if;
      if In_Flight = 0 and then not Panned and then (Pan_X /= 0.0 or else Pan_Y /= 0.0)
        and then (not (Far_Wait and then Far_On) or else Far_Fresh)       --  (asked to wait for the far view: the pan too)
      then
         Cam.T_X := Cam.T_X + Pan_X;            --  glide there, streaming on the way
         Cam.T_Y := Cam.T_Y + Pan_Y;
         Panned := True;
         Put_Line ("panning by " & Img (Pan_X, 0) & "," & Img (Pan_Y, 0) & " m after"
                   & Castle.Render.Stacks_Resident'Image & " stacks");
      elsif In_Flight = 0 and then Panned and then Pan_Back and then not Pan_Home
        and then abs (Cam.X - Cam.T_X) + abs (Cam.Y - Cam.T_Y) < 0.5
      then
         Cam.T_X := Cam.T_X - Pan_X;            --  and back, the far view having filled
         Cam.T_Y := Cam.T_Y - Pan_Y;
         Pan_Home := True;
         Put_Line ("panning back with" & Castle.Render.Stacks_Resident'Image & " stacks");
      end if;

      Lap (6);
      Get_Framebuffer_Size (Win, Fw, Fh);
      if Fw > 0 and then Fh > 0 then
         Castle.Render.Draw (Castle.Camera.Eye (Cam), Castle.Camera.Target (Cam),
                             Castle.Camera.View_Proj (Cam, Float (Fw) / Float (Fh), Castle.Render.Far_Plane),
                             Natural (Fw), Natural (Fh), View_M);
         Hud_Stats.Stacks    := Castle.Render.Stacks_Resident;
         Hud_Stats.Quads     := Castle.Render.Quads_Resident;
         Hud_Stats.Edits     := Castle.Edits.Count;
         Hud_Stats.Awake     := Castle.Water.Awake_Count;
         Hud_Stats.Simulated := Castle.Water.Simulated_Count;
         Hud_Stats.Streaming := In_Flight;
         Castle.HUD.Build
           (W,
            (Clock      => Game_Clock,
             Weather    => Now_Weather,
             Snow       => (if Forced_Snow >= 0.0 then Forced_Snow else Climate.Snow (1)),
             Ice        => Climate.Ice,
             Focus_X    => Cam.X,
             Focus_Y    => Cam.Y,
             Focus_Z    => Cam.Z,
             Place_Held => Castle.Input.Held (Castle.Input.Place_Mode),
             Cursor     => Cursor_Hit,
             Under      => Under,
             Mouse_X    => Ptr_X,
             Mouse_Y    => Ptr_Y,
             Right_Click => Ptr_RClick,
             Seconds    => (if Record_N > 0 then 1.0 / 30.0 else Frame_Seconds),
             Show_Cursor => Script_N > 0 or else Mouse_Set),
            Hud_Stats, Tools, Show);
         if Tools.Note_Count /= Notes_Told then       --  what an order came to, for the log too
            Notes_Told := Tools.Note_Count;
            Put_Line (Castle.Text.Str (Tools.Note));
         end if;
         Castle.UI.End_Frame;
         Castle.UI.Draw;
         --  (a recording waits for its people; one with none asked for, of
         --  the land or the water, starts once the view has filled)
         if (Serfs_Out or else (Castle.Colony.Has_Stake and then (Recorded > 0 or else Colony_Ground_Ready))
             or else (Fill_Done >= 0.0 and then not Scn.Stake and then Lineup_N = 0 and then Walk_N = 0
                      and then Deer_N = 0 and then Deer_Walk_N = 0 and then Horses_N = 0))
           and then Record_N > 0 and then Recorded < Record_N
           --  (and, asked to wait for them, for the whole map and the far view: from then on without a break)
           and then (Recorded > 0
                     or else ((not (Far_Wait and then Far_On) or else Far_Fresh)
                              and then (not (Hold_Wait and then Whole_Map) or else Hold_Whole)))
         then
            Recorded := Recorded + 1;
            declare
               Num : constant String := Natural'Image (10_000 + Recorded);
            begin
               Castle.Render.Screenshot (To_String (Record_Dir) & "/frame_" & Num (3 .. Num'Last) & ".png",
                                         Natural (Fw), Natural (Fh));
            end;
            if Recorded = Record_N then
               Put_Line ("recorded" & Recorded'Image & " frames in " & To_String (Record_Dir));
               if Save_Path /= Null_Unbounded_String then
                  Do_Save (To_String (Save_Path));
               end if;
               Set_Window_Should_Close (Win, 1);
            end if;
         end if;
         if Castle.Input.Pressed (Castle.Input.Screenshot) then
            Castle.Render.Screenshot (To_String (Shot), Natural (Fw), Natural (Fh));
            Put_Line ("saved " & To_String (Shot));
         end if;
      end if;
      Frame := Frame + 1;
      Title_Frames := Title_Frames + 1;

      Lap (7);
      Cpu_Ms := Float (To_Duration (Clock - Frame_Start)) * 1000.0;
      if Hitch_Ms > 0.0 and then Cpu_Ms > Hitch_Ms then
         Put_Line ("hitch: frame" & Frame'Image & " took " & Img (Cpu_Ms, 0) & " ms: input and clock " & Img (Laps (1), 0)
                   & ", streaming " & Img (Laps (2), 0) & ", setting out " & Img (Laps (3), 0)
                   & ", the colony's steps " & Img (Laps (4), 0) & ", its edits " & Img (Laps (5), 0)
                   & ", figures and marks " & Img (Laps (6), 0) & ", drawing " & Img (Laps (7), 0)
                   & " (day " & Img (Float (Game_Clock / 24.0), 2) & ")");
      end if;
      Win_Cpu_Sum := Win_Cpu_Sum + Cpu_Ms;
      Win_Cpu_Max := Float'Max (Win_Cpu_Max, Cpu_Ms);
      Win_Gpu_Sum := Win_Gpu_Sum + Castle.Render.GPU_Millis;
      if Fill_Done >= 0.0 then
         Run_Frames := Run_Frames + 1;
         Run_Cpu_Sum := Run_Cpu_Sum + Cpu_Ms;
         Run_Cpu_Max := Float'Max (Run_Cpu_Max, Cpu_Ms);
         Run_Gpu_Sum := Run_Gpu_Sum + Castle.Render.GPU_Millis;
         --  (and once nothing more is coming in: the whole map held, the far view whole)
         if (Whole_Map or else Far_On) and then (not Whole_Map or else Hold_Done >= 0.0)
           and then (not Far_On or else Far_Whole)
         then
            Held_Frames := Held_Frames + 1;
            Held_Cpu_Sum := Held_Cpu_Sum + Cpu_Ms;
            Held_Gpu_Sum := Held_Gpu_Sum + Castle.Render.GPU_Millis;
            Held_Gpu_Max := Float'Max (Held_Gpu_Max, Castle.Render.GPU_Millis);
         end if;
         if Save_At > 0 and then Run_Frames = Save_At then
            Do_Save (To_String (Save_At_Path));
         end if;
         if Load_At > 0 and then Run_Frames = Load_At then
            Do_Load (To_String (Load_At_Path));
         end if;
      end if;

      if Dig_Set and then Dig_Late and then Fill_Done >= 0.0 then
         Dig_Set := False;
         declare
            N0 : constant Natural := Castle.Edits.Count;
         begin
            for B in 1 .. Dig_Count loop
               if Pour_Of (B) > 0.0 then
                  for X in Box (B, 1) .. Box (B, 4) loop
                     for Y in Box (B, 2) .. Box (B, 5) loop
                        Castle.Water.Pour (X, Y, Natural (Pour_Of (B) * 4.0 * Float (Castle.Water.Unit)));
                     end loop;
                  end loop;
               else
                  Edit_Box (Box (B, 1), Box (B, 2), Box (B, 3), Box (B, 4), Box (B, 5), Box (B, 6), Air);
               end if;
            end loop;
            Put_Line ("dug out" & Natural'Image (Castle.Edits.Count - N0) & " edits into the loaded view, rebuilding"
                      & Rebuilding'Image & " stacks");
         end;
      end if;

      if Fill_Set and then Fill_Done >= 0.0 and then not (Dig_Set and then Dig_Late) then
         Fill_Set := False;
         declare
            N0 : constant Natural := Castle.Edits.Count;
         begin
            Edit_Box (Integer (Fill_Box (1) * 4.0), Integer (Fill_Box (2) * 4.0), Integer (Fill_Box (3) * 4.0),
                      Integer (Fill_Box (4) * 4.0) - 1, Integer (Fill_Box (5) * 4.0) - 1,
                      Integer (Fill_Box (6) * 4.0) - 1, Plank);
            Put_Line ("filled with planks:" & Natural'Image (Castle.Edits.Count - N0) & " edits");
         end;
      end if;

      --  Live water: 10 ticks a second of real time (at most 3 a frame).
      --  (This read Now - Last after Last had been set to Now: always zero,
      --  so in play the water never moved; only --simticks ran it.)
      --  At most 6 ms of it a frame: past that the water slows down, not the
      --  game.  (A flood across a valley woke stack after stack and every
      --  frame waited for all of them.)
      --  (In a recording the water steps with the frames, a thirtieth of a
      --  second each, as the colony does: it ran at whatever pace the
      --  machine wrote frames, slow motion in the video.)
      Water_Clock := Float'Min (0.3, Water_Clock + (if Record_N > 0 then 1.0 / 30.0 else Frame_Seconds));
      declare
         Water_Start : constant Time := Clock;
         Ticked      : Boolean := False;
      begin
         while Water_Clock >= Castle.Water.Tick_Seconds loop
            Castle.Water.Tick;
            Castle.Falls.Follow;
            Ticked := True;
            Water_Ticks := Water_Ticks + 1;
            Water_Clock := Water_Clock - Castle.Water.Tick_Seconds;
            if To_Duration (Clock - Water_Start) > 0.006 then
               Water_Clock := 0.0;
               exit;
            end if;
         end loop;
         if Ticked then
            Follow_Surface;
            Last_Water_Tick := Clock;
         end if;
      end;
      Castle.Render.Set_Water_Blend
        (Float (To_Duration (Clock - Last_Water_Tick)) / Castle.Water.Tick_Seconds);
      Dry_Water;
      if Castle.Water.Capped and then not Cap_Told then
         Put_Line ("water: more than" & Integer'Image (Castle.Water.Max_Awake)
                   & " stacks would be moving; the rest holds still until some settle");
         Cap_Told := True;
      end if;
      if Sim_Ticks > 0 and then Fill_Done >= 0.0 and then not (Dig_Set and then Dig_Late) and then not Fill_Set then
         for T in 1 .. Sim_Ticks loop
            Castle.Water.Tick;
            Castle.Falls.Follow;
         end loop;
         Follow_Surface;
         Follow_Surface;                      --  shown at rest: previous = current
         Put_Line ("ran" & Sim_Ticks'Image & " water ticks:" & Castle.Water.Awake_Count'Image & " stacks awake,"
                   & Castle.Water.Simulated_Count'Image & " simulated");
         Report_Water;
         Report_Boxes;
         Sim_Ticks := 0;
      end if;
      for R of Castle.Water.Take_Changed loop
         Remesh (R.CX, R.CY);
      end loop;

      --  (a running colony edits its ground all the time, so the rebuilds are
      --  not waited for once it has one)
      if Frames > 0 and then Frame >= Frames and then In_Flight = 0
        and then (not (Hold_Wait and then Whole_Map) or else Hold_Whole)
        and then (not (Far_Wait and then Far_On) or else Far_Fresh)
        and then Held_Frames >= Settle_Frames
        and then (Load_At = 0 or else Run_Frames > Load_At)
        and then (Rebuilding = 0 or else Castle.Colony.Has_Stake)
        and then not (Dig_Set and then Dig_Late) and then not Fill_Set and then Sim_Ticks = 0
        and then (not Panned or else abs (Cam.X - Cam.T_X) + abs (Cam.Y - Cam.T_Y) < 0.5)
        and then (not (Panned and then Pan_Back) or else Pan_Home)
      then
         Castle.Render.Screenshot (To_String (Shot), Natural (Fw), Natural (Fh));
         Put_Line ("view filled in " & Img (Fill_Done, 2) & " s,"
                   & Castle.Render.Stacks_Resident'Image & " stacks,"
                   & Castle.Render.Quads_Resident'Image & " quads ("
                   & Img (Float (Castle.Render.Quads_Resident) * 8.0 / 1_048_576.0) & " MB),"
                   & Castle.Render.Draws_Last_Frame'Image & " draws last frame"
                   & (if Castle.Render.Stacks_Skipped > 0
                      then ";" & Castle.Render.Stacks_Skipped'Image & " stacks found no room in the arena" else ""));
         Put_Line ("worker time per stack " & Img (Worker_Ms / Float (Integer'Max (1, Meshed)), 2)
                   & " ms (generate + mesh), " & Img (Float (Castle.Render.Quads_Resident)
                   / Float (Integer'Max (1, Castle.Render.Stacks_Resident)), 0) & " quads per stack");
         if Run_Frames > 0 then
            Put_Line ("after the fill:" & Run_Frames'Image & " frames, gpu "
                      & Img (Run_Gpu_Sum / Float (Run_Frames), 2) & " ms, cpu "
                      & Img (Run_Cpu_Sum / Float (Run_Frames), 2) & " ms (max "
                      & Img (Run_Cpu_Max, 2) & ")");
         end if;
         if Held_Frames > 0 then
            Put_Line ("settled (the map held, the far view whole):" & Held_Frames'Image & " frames, gpu "
                      & Img (Held_Gpu_Sum / Float (Held_Frames), 2) & " ms (the longest "
                      & Img (Held_Gpu_Max, 2) & "), cpu "
                      & Img (Held_Cpu_Sum / Float (Held_Frames), 2) & " ms");
            if Castle.Render.Far_Shadow_Draws > 0 then
               Put_Line ("the far shadows:" & Castle.Render.Far_Shadow_Draws'Image & " maps drawn in the run");
            end if;
         end if;
         if Whole_Map then
            declare
               N : Natural := 0;
            begin
               for CX in 0 .. Chunks_XY - 1 loop
                  for CY in 0 .. Chunks_XY - 1 loop
                     if Held (CX, CY) then
                        N := N + 1;
                     end if;
                  end loop;
               end loop;
               Put_Line ("the map held:" & N'Image & " of" & Integer'Image (Chunks_XY * Chunks_XY) & " stacks"
                         & (if Hold_Done >= 0.0 then ", all of it " & Img (Hold_Done, 1) & " s after the first frame"
                            else " (not all of it yet)")
                         & ";" & Holds_Taken'Image & " came without a mesh, "
                         & Img (Hold_Ms / Float (Integer'Max (1, Holds_Taken)), 2) & " ms of a worker each;"
                         & " the main thread gave the holding " & Img (Hold_Main_Ms, 0) & " ms in all, "
                         & Img (Hold_Main_Max, 2) & " in its worst frame");
            end;
         end if;
         if Far_On then
            Put_Line ("the far view:" & Castle.Render.Far_Tiles_Resident'Image & " tiles,"
                      & Castle.Render.Far_Quads_Resident'Image & " quads ("
                      & Img (Float (Castle.Render.Far_Quads_Resident) * 8.0 / 1_048_576.0) & " MB),"
                      & Castle.Render.Far_Draws_Last_Frame'Image & " of them drawn in the last frame ("
                      & Castle.Render.Far_Sent_Last_Frame'Image & " quads sent);"
                      & Far_Made'Image & " made, " & Img (Far_Ms / Float (Integer'Max (1, Far_Made)), 1)
                      & " ms of a worker each"
                      & (if Far_Done >= 0.0 then "; whole " & Img (Far_Done, 1) & " s after the first frame"
                         else "; not whole yet") & (if Far_Whole then "" else " (some wanted now)"));
         end if;
         if Castle.Streaming.Lost > 0 then
            Put_Line ("STREAMING LOST" & Castle.Streaming.Lost'Image & " jobs: the queue was full");
         end if;
         for K in 1 .. Probe_N loop
            declare
               Bx : constant Integer := Integer (Float'Floor (Probes (K).X * 4.0));
               By : constant Integer := Integer (Float'Floor (Probes (K).Y * 4.0));
               Bz : constant Integer := Integer (Float'Floor (Probes (K).Z * 4.0));
            begin
               Put_Line ("block at " & Img (Probes (K).X, 2) & ", " & Img (Probes (K).Y, 2) & ", " & Img (Probes (K).Z, 2)
                         & ": " & Castle.World_Blocks.Block_At (Bx, By, Bz).Mat'Image
                         & (if not Held (Bx / Chunk_B, By / Chunk_B) then " (its stack is not held)"
                            elsif States (Bx / Chunk_B, By / Chunk_B) = Loaded then " (its stack is drawn)"
                            else " (its stack is held and not drawn)"));
            end;
         end loop;
         if Show_Mem then
            Put_Mem;
         end if;
         Put_Line ("camera: wanted " & Img (Cam.Dist, 1) & " m at tilt " & Img (Cam.Pitch, 2)
                   & ", held at " & Img (Cam.Held, 1) & " m and tilt " & Img (Cam.Held_Pitch, 2)
                   & " to stay clear of the ground");
         Put_Line ("saved " & To_String (Shot));
         Put_Line ("water ticks run in real time:" & Water_Ticks'Image & ";" & Castle.Water.Awake_Count'Image
                   & " stacks awake," & Castle.Water.Simulated_Count'Image & " simulated");
         if Castle.Falls.Sheets > 0 then
            Put_Line ("falls: sheets over" & Castle.Falls.Sheets'Image & " columns;" & Air_Builds'Image
                      & " stacks built again to draw them");
         end if;
         if Hitch_Ms > 0.0 then            --  (with --hitch: what the walking map had to read again, and how)
            Put_Line ("walking map read anew:" & Castle.Nav.Totals.Stacks_Built'Image & " stacks whole,"
                      & Castle.Nav.Totals.Stacks_Mended'Image & " mended where the ground changed");
         end if;
         if Castle.Water.Simulated_Count > 0 then
            Report_Water;
         end if;
         if Dig_Count > 0 then
            Report_Boxes;
         end if;
         if Save_Path /= Null_Unbounded_String then
            Do_Save (To_String (Save_Path));
         end if;
         exit;
      end if;

      if Now - Title_Clock >= 0.5 then
         declare
            N : constant Float := Float (Integer'Max (1, Title_Frames));
         begin
            Hud_Stats.Fps     := Float (Title_Frames) / Float (Now - Title_Clock);
            Hud_Stats.Gpu_Ms  := Win_Gpu_Sum / N;
            Hud_Stats.Cpu_Ms  := Win_Cpu_Sum / N;
            Hud_Stats.Cpu_Max := Win_Cpu_Max;
            Castle.Platform.Set_Title
              (Win, "Castle  " & Img (Float (Title_Frames) / Float (Now - Title_Clock), 0) & " fps"
               & "  gpu " & Img (Win_Gpu_Sum / N, 2) & " ms"
               & "  cpu " & Img (Win_Cpu_Sum / N, 2) & " ms (max " & Img (Win_Cpu_Max, 1) & ")"
               & "  " & Date_Text
               & "  " & Img (Cam.X, 0) & "," & Img (Cam.Y, 0)
               & "  " & Img (Float (Castle.Render.Quads_Resident) / 1.0E6) & "M quads"
               & "  [" & (if Castle.Input.Held (Castle.Input.Place_Mode) or else Tools.Place
                          then "place " & Material'Image (Palette (Pick)) else "dig")
               & (case Brush is when 1 => " 25 cm", when 4 => " 1 m", when others => " 2 m") & "]"
               & (if Castle.Edits.Count > 0 then Castle.Edits.Count'Image & " edits" else "")
               & (if Castle.Water.Awake_Count > 0 then "  water:" & Castle.Water.Awake_Count'Image & " awake" else "")
               & (if In_Flight > 0 then "  streaming" & In_Flight'Image else ""));
         end;
         Title_Clock := Now;
         Title_Frames := 0;
         Win_Cpu_Sum := 0.0;
         Win_Cpu_Max := 0.0;
         Win_Gpu_Sum := 0.0;
      end if;

      Swap_Buffers (Win);
   end loop;

   if Bird_Stats then
      Put_Line ("birds:" & Castle.Birds.Count'Image & " submitted in the last frame");
   end if;
   if Deer_Stats then
      declare
         B : constant Castle.Animals.Back_Count := Castle.Animals.Backs;
      begin
         Put_Line ("deer:" & B.Frames'Image & " drawn (a deer a frame);" & B.Long'Image
                   & " with the hips and the withers more than "
                   & Castle.Text.Img (Float (Castle.Animals.Long_Back), 2)
                   & " backs' lengths apart; the furthest " & Castle.Text.Img (B.Longest, 2));
      end;
   end if;
   if Leaf_Stats then
      Put_Line ("stable leaf:" & Leaf_Frames'Image & " frames hung;" & Leaf_Moving'Image & " open or moving;"
                & Leaf_In_Horse'Image & " within 0.30 m of a horse's back as drawn," & Leaf_In_Head'Image
                & " within 0.15 m of its neck and head;" & Leaf_In_Band'Image
                & " within 0.25 m of one of the band; open or moving, the nearest a back came "
                & (if Leaf_Horse_M > 1.0e6 then "-" else Castle.Text.Img (Leaf_Horse_M, 2) & " m")
                & ", a neck or head " & (if Leaf_Head_M > 1.0e6 then "-" else Castle.Text.Img (Leaf_Head_M, 2) & " m")
                & " (" & (if Leaf_Off_M > 1.0e6 then "-" else Castle.Text.Img (Leaf_Off_M, 2) & " m")
                & " to what of it is more than 0.25 m from its hinge)");
   end if;
   if Castle.Snow_Trails.Renderer.Enabled then
      Castle.Snow_Trails.Renderer.Report;
   end if;
   Castle.Streaming.Stop;
   Castle.Platform.Close (Win);
end Castle_Game;
