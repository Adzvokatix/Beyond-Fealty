with Castle.Math; use Castle.Math;

--  A bow travels with its quiver. A builder's roll holds the mallet and
--  thatching paddle. The pot stays over the fire when the ladle changes hands.
package Castle.Equipment is
   type Tool is (Axe, Builders_Roll, Bow, Bucket, Pickaxe, Ladle, Shovel, Sickle);
   type Kit is array (Tool) of Boolean;
   Empty : constant Kit := [others => False];
   type Counts is array (Tool) of Natural;
   Opening : constant Counts := [4, 6, 3, 4, 4, 1, 6, 3];
   --  Provisional intervals in completed jobs. A builder counts bouts
   --  that actually placed blocks. A bow counts shots, even on a miss.
   Service_After : constant Counts :=
     [Axe => 96, Builders_Roll => 4_096, Bow => 180, Bucket => 240, Pickaxe => 768, Ladle => 192, Shovel => 512,
      Sickle => 384];
   Service_S : constant := 6.0;
   --  A wooden ladle is a carved implement. The iron pot stays at the fire.
   --  Append only. Projects are saved by position for a carpenter en route.
   type Project is (No_Project, Workbench, Carve_Ladle, Make_Bucket, Carve_Roll,
                    Frame_Shed, Fit_Trestle, Thatch_Shed,
                    Raise_Screen, Frame_Passage, Fit_Log_Rack, Hang_Shutters, Stock_Rack, Take_Blank,
                    Make_Table, Make_Stool, Make_Shelves,
                    Frame_Store, Thatch_Store, Stock_Store, Take_Log, Make_Smoking_Rack);
   subtype Store_Work is Project range Frame_Store .. Take_Log;
   subtype Household_Piece is Project range Make_Table .. Make_Shelves;
   --  Keep the saved numbers of the four covered-store jobs. Orders
   --  for workplaces travel like domestic pieces, but make no spares.
   subtype Furniture is Project
     with Static_Predicate => Furniture in Household_Piece | Make_Smoking_Rack;
   subtype Extension is Project range Frame_Shed .. Thatch_Shed;
   subtype Enclosure is Project range Raise_Screen .. Hang_Shutters;

   --  A delivery belongs to the house, even between carpenters. A stroke
   --  advances from a delivery to the next finished piece.
   type Shed_Stage is (Bare, Frame_Log, Framed, Trestle_Log, Equipped, Roof_Straw, Covered);
   function Supplied (S : Shed_Stage) return Boolean is (S in Frame_Log | Trestle_Log | Roof_Straw);
   function Next_Piece (S : Shed_Stage) return Project is
     (case S is
         when Bare | Frame_Log => Frame_Shed,
         when Framed | Trestle_Log => Fit_Trestle,
         when Equipped | Roof_Straw => Thatch_Shed,
         when Covered => No_Project);

   --  A first bulky order proves there is work for the covered trestle.
   --  Each subsequent pair is a delivery and the fitting it paid for.
   type Room_Stage is (Open_Shop, Requested, Screen_Log, Screened, Passage_Log, Partitioned,
                       Rack_Log, Racked, Shutter_Log, Enclosed);
   subtype Rack_Count is Natural range 0 .. 2;
   function Supplied (R : Room_Stage) return Boolean is
     (R in Screen_Log | Passage_Log | Rack_Log | Shutter_Log);
   function Next_Piece (R : Room_Stage) return Project is
     (case R is
         when Requested | Screen_Log => Raise_Screen,
         when Screened | Passage_Log => Frame_Passage,
         when Partitioned | Rack_Log => Fit_Log_Rack,
         when Racked | Shutter_Log => Hang_Shutters,
         when Open_Shop | Enclosed => No_Project);
   function Timber_Due (R : Room_Stage) return Natural is
     (if R = Open_Shop then 0 else (Room_Stage'Pos (Enclosed) - Room_Stage'Pos (R)) / 2);
   subtype Product is Project range Carve_Ladle .. Carve_Roll;
   Output : constant array (Product) of Tool :=
     [Carve_Ladle => Ladle, Make_Bucket => Bucket, Carve_Roll => Builders_Roll];
   function Name (T : Tool) return String is
     (case T is
         when Axe => "axe", when Builders_Roll => "builder's tools", when Bow => "bow and quiver",
         when Bucket => "bucket", when Pickaxe => "pickaxe", when Ladle => "ladle", when Shovel => "shovel",
         when Sickle => "sickle");
   function Name (P : Project) return String is
     (case P is
         when No_Project => "spare timber", when Workbench => "workbench",
         when Product => Name (Output (P)),
         when Frame_Shed => "shed frame", when Fit_Trestle => "trestle", when Thatch_Shed => "shed roof",
         when Raise_Screen => "workroom screen", when Frame_Passage => "workroom doorway",
         when Fit_Log_Rack => "timber rack", when Hang_Shutters => "trestle shutters",
         when Stock_Rack | Take_Blank => "workroom stock",
         when Make_Table => "trestle table", when Make_Stool => "stool",
         when Make_Shelves => "tool shelf", when Make_Smoking_Rack => "smoking rack",
         when Frame_Store => "timber store frame", when Thatch_Store => "timber store roof",
         when Stock_Store | Take_Log => "covered timber store");

   --  The grip points are measured from the resident's feet.
   function Rack_X (T : Tool) return Float is
     (if T = Sickle then -1.015 else (Float (Tool'Pos (T)) - 2.5) * 0.29);
   Rack_Y : constant := 0.075;
   Rack_Z : constant := 0.88;
   Quiver_Aside : constant := 0.175;
   Quiver_Out : constant := 0.235;
   function Quiver_At (Grip, Across : Vec3) return Vec3 is
     (Grip - Across * Quiver_Aside - Cross ((0.0, 0.0, 1.0), Across) * (Quiver_Out - Rack_Y));
   Shelf_Reach : constant := 0.54;
   Shelf_Height : constant := 1.16;
   Hook_Spacing : constant := 0.40;
   Shelf_Turn : constant := 0.45;  --  fraction of fitting time spent turning the shelf upright
   type Action is (Free, Take_Tool, Return_Tool, Lift_Food, Carry_Food, Tip_Food, Stir_Pot,
                   Service_Tool, Carry_Tool, Give_Tool, Receive_Tool, Hang_Tool, Unhook_Tool, Fit_Shelf,
                   Strike_Stone, Dip_Bucket, Lift_Stones, Carry_Stones, Set_Stones, Lay_Stone,
                   Stow_Stones, Unload_Stones, Reap_Straw,
                   Fill_Crock, Carry_Crock, Stow_Crock, Unload_Crock, Set_Crock,
                   Fill_Pouch, Carry_Pouch, Scatter_Seed, Bank_Hearth);
   subtype Seed_Work is Action range Fill_Pouch .. Scatter_Seed;
   subtype Crock_Work is Action range Fill_Crock .. Set_Crock;
   Crock_Half_M : constant := 0.20;   --  handle centre from the middle
   Crock_Grip_M : constant := 0.15;   --  above the base
   function Crock_On_Bed (Ground, Direction : Vec3) return Vec3 is
     (Ground - Direction * 0.48 + (0.0, 0.0, 0.865));  --  boards and a pad
   function Crock_At_Fire (Ground, Direction : Vec3) return Vec3 is
     (Ground + Direction * 0.34 + (0.0, 0.0, 0.15));   --  top of a ring stone
   subtype Stone_Handling is Action range Lift_Stones .. Unload_Stones;
   subtype Rail_Stones is Action range Stow_Stones .. Unload_Stones;
   --  The cook's palms meet over the serving board inside the linen.
   --  Use the same grip on the tub and on the way to the pot.
   Joint_Grip_M : constant := 0.065;
   Tub_Board_M  : constant := 0.50;
   Tub_Grip_M   : constant := Tub_Board_M + Joint_Grip_M;
   Rail_Grip_M  : constant := 1.04;   --  tied joint hanging over the tub

   type Ingredient is (Red_Meat, Greens, Fruit, Grain, Honey, River_Fish);
   type Hand_Work is record
      Kind     : Action := Free;
      Target   : Vec3 := (0.0, 0.0, 0.0);
      Progress : Float range 0.0 .. 1.0 := 0.0;
      Which    : Tool := Axe;
      Food     : Ingredient := Greens;
      Amount   : Natural := 0;
      Quiver   : Vec3 := (0.0, 0.0, 0.0);  --  free hand at the rack
      Tray     : Vec3 := (0.0, 0.0, 0.0);  --  ground beneath the stone tray or the sheaf
   end record;
   At_Rest : constant Hand_Work := (others => <>);
end Castle.Equipment;
