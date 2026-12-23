separate (Castle.Colony)
function Status (I : Positive) return String is
   M : Member renames Band (I);
   function N_Of (N : Natural) return String is
     (Natural'Image (N) (2 .. Natural'Image (N)'Last));
   function Fetching_Straw return Boolean is (M.Cell > 0 and then Cells (M.Cell).Kind = Straw);
   function Tent_Work return String is
      P : constant Camp_Pack_View := Hand_Pack (I);
      Load : constant String := (case P.Kind is
                                   when Train_Goods.Fly => "canvas",
                                   when Train_Goods.Poles => "poles",
                                   when Train_Goods.Blankets => "bedrolls");
   begin
      if M.State = Unrolling then
         return (case P.Kind is
                    when Train_Goods.Fly => "laying out canvas for tent",
                    when Train_Goods.Poles => "raising tent",
                    when Train_Goods.Blankets => "spreading blankets in tent") & P.Row'Image;
      end if;
      return (if M.State = Taking_Pack then "lifting " else "carrying ") & Load & " for tent" & P.Row'Image;
   end Tent_Work;
   function Joiners_Work return String is
      P : constant EQ.Project := Bench_Order;
   begin
      return (if P = EQ.No_Project then "a shelf or a barrel" else "the " & EQ.Name (P));
   end Joiners_Work;
   --  (the place it is at or going to is one of a stockyard ordered removed: Remove_Stockpile)
   function From_Old_Yard return Boolean is
     (M.Cell in 1 .. N_Cells and then Cells (M.Cell).Zone in 1 .. N_Zones
      and then Zones (Cells (M.Cell).Zone).Yard and then Zones (Cells (M.Cell).Zone).Leaving);
   --  the house it is building, as it is spoken of
   --  (the storehouse by its name: its builder was said to be levelling the ground "for a hovel")
   function Its_House return String is
     (if M.Site in 1 .. N_Houses and then M.Site = Store_House then "the storehouse"
      elsif M.Site in 1 .. N_Houses and then Castle.Buildings."=" (Houses (M.Site).F.Kind, Castle.Buildings.Storehouse)
      then "the new storehouse"
      elsif M.Site in 1 .. N_Houses and then Castle.Buildings."=" (Houses (M.Site).F.Kind, Castle.Buildings.Granary) then "the granary"
      elsif M.Site in 1 .. N_Houses and then Hut_Zone (Houses (M.Site).Zone) then "the fisher's hut"
      elsif M.Site in 1 .. N_Houses and then Home_Of (I) = M.Site then "its own hovel"
      elsif M.Site in 1 .. N_Houses and then Houses (M.Site).Owner in 1 .. N_Members
      then Name_Of (Houses (M.Site).Owner) & "'s hovel"
      else "a hovel");
   --  (and one coming down)
   function What_Goes return String is
     (if Its_House = "the new storehouse" then "the old storehouse"
      elsif Its_House in "the granary" | "the fisher's hut" then Its_House
      else "a hovel");
   --  The place it is at or going to is within a farmstead's granary, or on the lot of one.
   function In_The_Granary return Boolean is (M.Cell in 1 .. N_Cells and then Cells (M.Cell).Fit = Crib);
   function On_Its_Lot return Boolean is
     (M.Cell in 1 .. N_Cells and then not Cells (M.Cell).Overflow and then Granary_Of (Cells (M.Cell).Zone) > 0);
   --  That place is cleared for the granary's sake, and not because the whole lot is to go.
   function Off_Its_Ground return Boolean is
     (On_Its_Lot and then Cells (M.Cell).Closed and then not Zones (Cells (M.Cell).Zone).Leaving
      and then Granary_At (Cells (M.Cell).Zone).Stage in Clearing | Emptying);
   --  The building a load brought out of the stockyard is for, once it is known.
   function Raised_There return String is
      H : constant Natural := Door_Load (I).Site;
   begin
      return (if H in 1 .. N_Houses and then Granary_Of (Houses (H).Zone) = H then "the granary being built"
              elsif H in 1 .. N_Houses and then Hut_Zone (Houses (H).Zone) then "the fisher's hut being built"
              else "a hovel being built");
   end Raised_There;
   function Doing_Now return String is
   begin
   case M.State is
      when To_Lodge    => return "walking to the hunting lodge";
      when To_Lookout  => return "scouting the hunting ground";
      when Angling_Trip => return Anglers.Status (I);
      when Awaiting_Kit =>
         return "waiting for " & EQ.Name (Next_Tool (M)) & " from the stockyard";
      when To_Worker | Passing_Kit =>
         return (if M.State = Passing_Kit then "handing " else "bringing ")
           & EQ.Name (M.Parcel.Which) & " to " & Name_Of (M.Parcel.Recipient);
      when Servicing =>
         return "servicing " & EQ.Name (Next_Tool (M)) & " at the tool rack";
      when Tent_Job =>
         for K in Bindings'Range loop
            if Bindings (K).Hand = I then
               return (if M.State = To_Tent then "going to tent"
                       elsif not Bind_Now (Camp_Tents (K)) then "reopening tent"
                       else "packing tent") & K'Image;
            end if;
         end loop;
         return "tending camp";
      when To_Rack_Load => return (if Rack_Move.Phase = RD.Unloading then "going to unload the kit cart"
                                   else "going to move the tool rack");
      when Join_Rack => return (if Rack_Move.Phase = RD.Folding then "taking down the tool rack" else "joining the tool rack");
      when Lift_Rack_Load | Carry_Rack_Load | Set_Rack_Load =>
         return (if M.State = Lift_Rack_Load then "lifting " elsif M.State = Carry_Rack_Load then "carrying "
                 else "setting down ")
           & (if Rack_Move.Next in RD.Pails then "a bucket" elsif Rack_Move.Next in RD.Timber then "rack boards"
              else "spare tools");
      when To_Baggage => return "going for tent supplies";
      when Taking_Pack | To_Pitch | Unrolling => return Tent_Work;
      when To_Bundle => return "collecting the " & EQ.Name (Bundle.Kind);
      when Taking_Table =>
         return "lifting the " & (if Bundle.Kind = EQ.Make_Table then "table boards" else EQ.Name (Bundle.Kind));
      when To_Dwelling =>
         if Bundle.To_Store > 0 then
            return "taking the " & EQ.Name (Bundle.Kind) & " to the storehouse";
         end if;
         return "bringing a " & (if Bundle.Kind = EQ.Make_Table then "table" else EQ.Name (Bundle.Kind)) & " to house "
           & N_Of (Bundle.Home);
      when Erecting_Table =>
         return (if Bundle.To_Store > 0 then "storing the " else "setting up the ") & EQ.Name (Bundle.Kind);
      when To_Bench | At_Bench =>
         return (if M.Use_For = For_Workshop then
                   (if M.State = At_Bench then "setting down a log for " else "bringing a log for ") & EQ.Name (M.Project)
                 elsif M.Project = EQ.No_Project then "recovering timber from the carpenter's bench"
                 elsif M.Project = EQ.Take_Blank then "taking timber from the workroom rack"
                 elsif M.Project = EQ.Stock_Rack then "storing a log in the workroom"
                 elsif M.Project = EQ.Take_Log then "taking a long log for the trestle"
                 elsif M.Project = EQ.Stock_Store then "stacking a log under cover"
                 elsif M.Carried > 0 then "bringing " & (if M.Carry = Straw then "straw" else "a log")
                   & " for the " & EQ.Name (M.Project)
                 elsif M.State = To_Bench then "going to make " & EQ.Name (M.Project)
                 elsif M.Project = EQ.Workbench then "building the carpenter's workbench"
                 elsif M.Project = EQ.Frame_Shed then "raising the workshop frame"
                 elsif M.Project = EQ.Fit_Trestle then "fitting the workshop trestle"
                 elsif M.Project = EQ.Thatch_Shed then "thatching the workshop"
                 elsif M.Project = EQ.Frame_Store then "framing the timber store"
                 elsif M.Project = EQ.Thatch_Store then "thatching the timber store"
                 elsif M.Project = EQ.Raise_Screen then "raising the workroom partition"
                 elsif M.Project = EQ.Frame_Passage then "framing the workroom doorway"
                 elsif M.Project = EQ.Fit_Log_Rack then "fitting the timber rack"
                 elsif M.Project = EQ.Hang_Shutters then "hanging the trestle shutters"
                 else "making " & EQ.Name (M.Project) & (if At_Shed then " at the trestle" else " at the workbench"));
      when To_Kit | Exchanging =>
         if M.State = To_Kit and then Rack_Busy (I) then
            return "waiting for room at the tool rack";
         end if;
         return (if Giving_Back (M) then "returning " else "collecting ")
           & (if Giving_Back (M) and then (if M.Parcel.In_Hand then M.Parcel.Uses = EQ.Service_After (M.Parcel.Which)
                                           else Worn (M, Next_Tool (M))) then "worn " else "")
           & EQ.Name (Next_Tool (M))
           & (if M.Parcel.Recipient /= 0 then " for " & Name_Of (M.Parcel.Recipient) else "")
           & (if Store_Stands then " at the stockyard" else " at the square");
      when Making    => return "making a ladder";
      when To_Fitting =>
         return "carrying a log to make " & (if M.Cell in 1 .. N_Cells and then Cells (M.Cell).Fit = Shelf
                                              then "a shelf" else "a barrel") & " in the storehouse";
      when Fitting_Out =>
         return "making " & (if M.Cell in 1 .. N_Cells and then Cells (M.Cell).Fit = Shelf then "a shelf"
                             else "a barrel") & " in the storehouse";
      when To_Ladder => return "going for the ladder";
      when To_Site   =>
         return (if M.Site in 1 .. N_Houses and then Houses (M.Site).Raze and then M.Site_Patch = 0
                 then "going to take down " & What_Goes
                 elsif M.Carried > 0 and then M.Carry = Ladder then "carrying the ladder to " & Its_House
                 elsif M.Carried > 0 and then M.Carry = Wood then "carrying a log to " & Its_House
                 elsif M.Carried > 0 and then M.Carry = Stone then "carrying stone to " & Its_House
                 elsif M.Carried > 0 then "carrying " & N_Of (M.Carried) & " " & Name (M.Carry) & " to " & Its_House
                 elsif M.Site_Patch > 0 and then Site_Tools and then M.Duty /= Level_Ground
                 then "going to lay foundation stone for " & Its_House
                 elsif M.Site_Patch > 0 then "going to make the ground ready for " & Its_House
                 else "going to work on " & Its_House);
      when Raising   =>
         return (if M.Site in 1 .. N_Houses and then Houses (M.Site).Raze and then M.Site_Patch = 0
                 then (if Work_Crews and then Helping (I) then "receiving materials from " else "taking down ")
                   & What_Goes
                 elsif M.Site_Patch > 0 and then Site_Tools and then M.Duty /= Level_Ground
                 then "laying foundation stone for " & Its_House
                 elsif M.Site_Patch > 0 then "levelling the ground for " & Its_House
                 elsif M.Site in 1 .. N_Houses and then Houses (M.Site).Placed < Houses (M.Site).Floor_N
                 then (if Floor_Boards and then Houses (M.Site).F.Floor = Plank then "laying the boards of " else "beating the floor of ")
                   & Its_House
                 elsif M.Site in 1 .. N_Houses and then Houses (M.Site).Placed < Houses (M.Site).Frame_N
                 then "raising the frame of " & Its_House
                 elsif M.Site in 1 .. N_Houses and then Houses (M.Site).Placed < Houses (M.Site).Walls_N
                 then (if Its_House = "the granary" then "boarding the walls of " else "daubing the walls of ") & Its_House
                 elsif M.Site in 1 .. N_Houses and then Houses (M.Site).Placed < Houses (M.Site).Roof_N
                 then "thatching " & Its_House
                 elsif M.Site in 1 .. N_Houses and then Houses (M.Site).Cover_N < Houses (M.Site).Total
                   and then Houses (M.Site).Placed >= Houses (M.Site).Cover_N
                 then "smoothing the coverings' roofs by " & Its_House
                 else "trimming the thatch of " & Its_House);
      when To_Bush   => return "going to pick berries";
      when Picking   => return "picking berries (" & N_Of (M.Carried) & ")";
      when To_Store  =>
         return (if M.Use_For = For_Staging
                 then "taking " & N_Of (M.Carried) & " " & Name (M.Carry) & " from a stockpile to the storehouse's staging"
                 elsif In_The_Granary then "taking " & N_Of (M.Carried) & " " & Name (M.Carry) & " to the granary"
                 elsif M.Cell in 1 .. N_Cells and then Seeds.Farm (Cells (M.Cell).Zone)
                 then "taking " & N_Of (M.Carried) & " " & Name (M.Carry) & " to the farmstead"
                 elsif M.Carry = Ladder then "carrying the ladder to the stockpile"
                 elsif M.Cell = 0 and then M.Pile > 0 then "carrying a log clear of the site"
                 elsif M.Carry = Wood then "carrying a log to the stockpile"
                 else "taking " & N_Of (M.Carried) & " " & Name (M.Carry) & " to the stockpile");
      when Storing   => return (if M.Cell = 0 and then M.Pile > 0 then "stacking a log beside the site"
                                elsif In_The_Granary then "putting " & Name (M.Carry) & " in the granary"
                                elsif M.Carry = Wood then "stacking a log" elsif M.Carry = Ladder then "putting the ladder down"
                                else "putting down " & Name (M.Carry));
      when To_Tree   => return (if M.Tree in 1 .. N_Trees and then Trees (M.Tree).Down
                                then "going to take a stump out of the stockpile" else "going to fell a tree");
      when Chopping  => return (if M.Tree in 1 .. N_Trees and then Trees (M.Tree).Down
                                then "taking a stump out of the stockpile" else "felling a tree");
      when To_Pile   => return "going for a log";
      when Lifting   => return "lifting a log";
      when To_Source =>
         if M.Fetch = Fish then
            return (if Lake_Collections.On_Ground (M) > 0 then "recovering a dropped catch"
                    else "collecting fish from a lakeside hut");
         end if;
         return "going for " & (if M.Fetch = Sticks and then M.Use_For = For_Frame then "deadwood"
                                else Name (M.Fetch))
           & (if M.Use_For in For_Ring | For_Frame then " for the hearth"
              elsif M.Use_For = For_Yard_Fire then " for the lumber yard's campfire"
              elsif M.Use_For = For_Wall then " for the square's wall"
              elsif M.Use_For = For_Pile_Wall then " for " & Wall_Whose (I)
              elsif M.Use_For = For_Bed then " for its bed" else "");
      when To_Patch  =>
         return (if M.Site_Seg > 0 then "going to lay the path"
                 elsif Mucking (M) then "going to clean a stall"
                 elsif Cleanout (M) then (if M.Patch in To_Heap then "carrying litter to the heap"
                                         else "going to recover spilled litter")
                 elsif Bedding (M) then "carrying straw to a stall"
                 elsif M.Use_For = For_Pen and then M.Patch = 1 then "carrying " & Name (M.Carry) & " to the stable's place for it"
                 elsif M.Use_For = For_Pen and then M.Patch = 2 then
                    "going for " & (if Manger_At (Feed_Zone (M.Other_Feed)).Hay_Staged > 0 then "hay" else "straw")
                    & " for the stable's trough"
                 elsif M.Use_For = For_Pen and then M.Patch = 3 then "carrying " & Name (M.Carry) & " to the stable's trough"
                 elsif M.Use_For = For_Pen and then M.Carried > 0
                 then (if M.Carry = Stone then "carrying stone to the stable's banks"
                       else "carrying " & (if M.Carry = Straw then "straw" else "a log") & " to the stable being built")
                 elsif M.Use_For = For_Pen and then M.Patch = 9 then "going to take down the old stable"
                 elsif M.Use_For = For_Pen and then Build_Stable > 0 and then Zones (Build_Stable).Built
                 then "going to wall the stable's banks"
                 elsif M.Use_For = For_Pen then "going to build the stable"
                 elsif M.Use_For = For_Wall and then M.Carried > 0
                 then "carrying " & N_Of (M.Carried) & " stone to the square's wall"
                 elsif M.Use_For = For_Pile_Wall and then M.Carried > 0
                 then "carrying " & N_Of (M.Carried) & " stone to " & Wall_Whose (I)
                 elsif M.Use_For = For_Pile_Ground then "going to level a stockpile's ground"
                 elsif M.Carry = Earth and then M.Carried > 0
                 then "carrying " & N_Of (M.Carried) & " earth to a hollow of the camp's ground"
                 else "going to make the camp's ground ready");
      when Tamping   =>
         return (if M.Site_Seg > 0 then "laying the path"
                 elsif Mucking (M) then "mucking out a stall"
                 elsif Cleanout (M) then (if M.Patch in To_Heap then "tipping litter onto the heap"
                                         else "lifting spilled litter")
                 elsif Bedding (M) then "spreading straw in a stall"
                 elsif M.Use_For = For_Pen and then M.Patch = 9 then "taking down the old stable"
                 elsif M.Use_For = For_Pen and then Build_Stable > 0 and then Zones (Build_Stable).Built
                 then "walling the stable's banks"
                 elsif M.Use_For = For_Pen and then Unpinning (I) then "taking out the stable's old end and cross fence"
                 elsif M.Use_For = For_Pen then "building the stable"
                 elsif M.Use_For = For_Wall and then M.Carried > 0 then "laying stone in the square's wall"
                 elsif M.Use_For = For_Pile_Wall and then M.Carried > 0 then "laying stone in " & Wall_Whose (I)
                 elsif M.Use_For = For_Pile_Ground then "levelling a stockpile's ground"
                 elsif M.Carry = Earth and then M.Carried > 0 then "filling a hollow of the camp's ground"
                 else "making the camp's ground ready");
      when To_Hearth => return "bringing a log to the household hearth";
      when At_Hearth => return "banking the hearth for the night";
      when To_Hive | At_Hive =>
         return (case M.Bee_Task is
                    when Make_Bench => "fitting a bench for the hives",
                    when Coil_Straw => "binding a straw skep",
                    when Fetch_Swarm => "collecting a wild swarm",
                    when House_Swarm => "settling a swarm on the bench",
                    when Take_Comb => "cutting comb for honey and wax",
                    when No_Bees => "at the orchard");
      when To_Orchard => return "carrying apple seed to the orchard";
      when Planting => return "planting apple pips";
      when To_Field =>
         return (if M.Muck_Full then "taking manure to strip" & M.Land'Image
                 elsif M.Muck_From > 0 then "going to collect manure"
                 elsif Field_Work (M.Farm_Z, M.Land) in Agr.Lift_Roots then "walking to lift vegetables on strip" & M.Land'Image
                 elsif Field_Work (M.Farm_Z, M.Land) in Agr.Reap_Grain then "walking to reap grain on strip" & M.Land'Image
                 elsif Field_Work (M.Farm_Z, M.Land) in Agr.Closing_Cut then "walking to mow strip" & M.Land'Image
                 elsif Field_Work (M.Farm_Z, M.Land) in Agr.Gather_Hay then "walking to lift hay on strip" & M.Land'Image
                 elsif M.Carry in Sowing_Seed then "carrying " & Name (M.Carry) & " to strip" & M.Land'Image
                 else "walking to break ground on strip" & M.Land'Image);
      when Pulling_Roots => return "lifting vegetables on strip" & M.Land'Image;
      when Cutting_Grain => return "reaping grain on strip" & M.Land'Image;
      when Mowing => return "mowing fallow grass on strip" & M.Land'Image;
      when Lifting_Hay => return "lifting dry hay on strip" & M.Land'Image;
      when Turning_Soil =>
         return (if M.Muck_Full then "spreading manure on strip" & M.Land'Image
                 elsif M.Muck_From > 0 then "lifting manure"
                 else "turning the soil on strip" & M.Land'Image);
      when Casting_Seed => return "sowing " & Name (M.Carry) & " on strip" & M.Land'Image;
      when To_Take   =>
         if M.Row_Z > 0 then
            return "fetching an apple for planting";
         elsif M.Farm_Z > 0 and then M.Cell > 0 then
            return "fetching " & Name (Cells (M.Cell).Kind) & " for strip" & M.Land'Image;
         end if;
         return (case M.Use_For is
                    when For_Pot  => "fetching " & (if M.Cell > 0 then Name (Cells (M.Cell).Kind) else "food")
                                     & " for the pot",
                    when For_Fire => "fetching wood for the fire",
                    when For_Seat => "fetching a log for a seat",
                    when For_Ring => "fetching stone for the hearth",
                    when For_Frame => "fetching a log for the hearth",
                    when For_Floor => "fetching earth for the camp's ground",
                    when For_House => "fetching "
                                      & (if M.Cell > 0 and then Cells (M.Cell).Kind = Ladder then "a ladder"
                                         elsif M.Cell > 0 then Name (Cells (M.Cell).Kind) else "what it takes")
                                      & " for " & Its_House,
                    when For_Bed => "fetching straw for its bed",
                    when For_Ladder => "fetching a log to make a ladder of",
                    when For_Fitting => (if Fetching_Straw then "fetching straw for the shed roof"
                                        else "fetching a log for " & Joiners_Work),
                    when For_Wall => "fetching stone for the square's wall",
                    when For_Pile_Wall => "fetching stone for " & Wall_Whose (I),
                    when For_Pen => (if Bedding (M) then "fetching straw for a stall"
                                     elsif M.Patch = 1 and then M.Cell in 1 .. N_Cells
                                     then "fetching " & Name (Cells (M.Cell).Kind) & " for the horses"
                                     elsif M.Cell > 0 and then Cells (M.Cell).Kind = Straw
                                     then "fetching straw for the stable being built"
                                     else "fetching a log for the stable being built"),
                    when For_Staging => "going for a load off a stockpile, for the storehouse's staging",
                    when For_Door => "fetching " & (if M.Cell > 0 then Name (Cells (M.Cell).Kind) else "a load")
                                     & (if (for some H in 1 .. N_Houses =>
                                              not Houses (H).Built and then Granary_Of (Houses (H).Zone) = H)
                                        then " for a building going up" else " for a hovel being built"),
                    when For_Bedding => "fetching straw for somebody's bed",
                    when For_Workshop => "fetching a log for " & EQ.Name (M.Project),
                    when For_Joiner => (if Fetching_Straw then "fetching straw" else "fetching a log") & " for the carpenter",
                    when For_Roofer => "fetching "
                                       & (if M.Cell > 0 and then Cells (M.Cell).Kind = Ladder then "a ladder"
                                          else "a log for a ladder") & " for a builder at a roof",
                    when For_Meal => "fetching food for the hungry at the camp",
                    when For_Yard_Fire => (if M.Cell > 0 and then Cells (M.Cell).Kind = Stone
                                           then "fetching stone for the lumber yard's campfire"
                                           else "fetching a log for the lumber yard's campfire"),
                    when For_Store | For_Stoke | For_Pile_Ground =>
                      (if From_Old_Yard then "fetching " & Name (Cells (M.Cell).Kind) & " out of the stockyard that is to go"
                       elsif In_The_Granary then "fetching " & Name (Cells (M.Cell).Kind) & " out of the granary"
                       elsif Off_Its_Ground
                       then "clearing " & Name (Cells (M.Cell).Kind) & " off the granary's ground"
                       elsif On_Its_Lot and then Cells (M.Cell).Kind = Grain and then Houses (Granary_Of (Cells (M.Cell).Zone)).Built
                       then "fetching grain for the granary"
                       elsif M.Cell in 1 .. N_Cells and then Cells (M.Cell).Kind in Sowing_Seed
                       then "fetching " & Name (Cells (M.Cell).Kind) & " for the farmstead"
                       else "fetching"));
      when Taking    =>
         return (if From_Old_Yard then "taking " & Name (Cells (M.Cell).Kind) & " out of the stockyard that is to go"
                 elsif In_The_Granary then "taking " & Name (Cells (M.Cell).Kind) & " out of the granary"
                 else "taking it from the stockpile");
      when To_Camp   =>
         if M.Carried = 0 then
            return (if M.Use_For = For_Stoke then "going to stoke the fire" else "going to the pot");
         end if;
         return (case M.Use_For is
                    when For_Pot  => "taking " & N_Of (M.Carried) & " " & Name (M.Carry) & " to the pot",
                    when For_Fire => (if M.Carry = Sticks then "taking sticks to the fire"
                                      else "carrying a log to the fire"),
                    when For_Seat => "carrying a log for a seat",
                    when For_Ring => "carrying " & N_Of (M.Carried) & " stone to the hearth",
                    when For_Frame => (if M.Carry = Sticks then "carrying deadwood to the hearth"
                                       else "carrying a log to the hearth"),
                    when For_Bed => "carrying straw to where it sleeps",
                    when For_Door => "carrying " & Name (M.Carry) & " to " & Raised_There,
                    when For_Bedding => "carrying straw to where somebody sleeps",
                    when For_Workshop | For_Joiner => (if M.Carry = Straw then "carrying straw" else "carrying a log") & " to the carpenter",
                    when For_Roofer => (if M.Carry = Ladder then "carrying a ladder to a builder at a roof"
                                        else "carrying a log for a ladder to a builder at a roof"),
                    when For_Meal => "carrying " & Name (M.Carry) & " to the hungry at the camp",
                    when For_Yard_Fire => (if M.Carry = Stone
                                           then "carrying " & N_Of (M.Carried) & " stone to the lumber yard's campfire"
                                           else "carrying a log to the lumber yard's campfire"),
                    when For_Store | For_Stoke | For_Floor | For_House | For_Ladder | For_Fitting | For_Wall | For_Pen
                       | For_Staging | For_Pile_Wall | For_Pile_Ground =>
                      "carrying");
      when Putting_In =>
         return (case M.Use_For is
                    when For_Pot  => "putting " & Name (M.Carry) & " in the pot",
                    when For_Fire => (if M.Carry = Sticks then "feeding the fire"
                                      elsif Labour_On and then Fuel_H <= 0.0 then "putting a log on the fire"
                                      else "stacking firewood"),
                    when For_Seat => "laying a seat log",
                    when For_Ring => "setting stones for the hearth",
                    when For_Frame => "setting up wood for the hearth",
                    when For_Bed => "making its bed",
                    when For_Door =>
                       (if Door_Load (I).Direct then "stacking " & Name (M.Carry) & " at " & Raised_There
                        elsif Raised_There = "a hovel being built" then "putting " & Name (M.Carry) & " down before a hovel's door"
                        else "putting " & Name (M.Carry) & " down before the granary"),
                    when For_Bedding => "making somebody's bed",
                    when For_Workshop | For_Joiner => "handing the carpenter " & (if M.Carry = Straw then "straw" else "a log"),
                    when For_Roofer => (if M.Carry = Ladder then "handing a builder a ladder"
                                        else "handing a builder a log for a ladder"),
                    when For_Meal => "handing out " & Name (M.Carry),
                    when For_Yard_Fire => (if M.Carry = Stone then "setting stones for the lumber yard's campfire"
                                           else "laying a log on the lumber yard's campfire"),
                    when For_Store | For_Stoke | For_Floor | For_House | For_Ladder | For_Fitting | For_Wall | For_Pen
                       | For_Staging | For_Pile_Wall | For_Pile_Ground =>
                      "putting it down");
      when Stoking   => return "stoking the fire";
      when Cooking   => return "stirring the stew";
      when To_Seat   => return (if M.Seat = Dining_Seat then "taking stew home" else "taking a bowl of stew to the fire");
      when Stalking  => return (if Sneaking_Now (I) then "stalking a deer" else "going after deer");
      when Aiming    => return "drawing the bow";
      when Recovering => return "letting the deer settle";
      when To_Cart    => return "going to the lord's cart for " & Name (Cart_Good (M));
      when Arriving   =>
         return (if Dismount (I) > 0.0 then "dismounting"
                 elsif Mount_Of (I) /= 0 then "riding in to the camp" else "walking in to the camp");
      when Leading    =>
         for T of Trains loop
            if T.Leader = I and then T.Leg = 11 then
               return "going for a horse, to lead it to the stable";
            elsif T.Leader = I and then T.Leg in 12 .. 20 then
               return "leading a horse to the stable";
            elsif T.Leader = I and then T.Cart = 0 and then T.Leg in 41 .. 44 then
               return (case T.Leg is
                          when 41     => "going for a horse to put it in its stall",
                          when 43     => "going for a horse in its stall",
                          when 44     => "waiting for a horse to come out of its stall",
                          when others => (if T.Phase = 1 then "leading a horse to its stall"
                                          else "leading a horse out to the pen"));
            elsif T.Leader = I and then T.Leg >= 21 then
               declare
                  Which : constant String := (if T.Cart = 3 then "the baggage cart"
                                              elsif T.Cart = 2 then "the kit cart" else "the lord's cart");
               begin
                  if T.Haul > 0 or else T.Leg in 31 .. 39 | 45 .. 50 then   --  (a stockhand's trip with it; 37 to 39 and
                                                                             --  45 to 50, turned about for home too)
                     return (case T.Leg is
                                when 21      => "going for a horse to take " & Which & " out",
                                when 22 | 23 => "leading a horse to " & Which,
                                when 24      => "backing a horse into the shafts of " & Which,
                                when 31 | 32 => (if T.Haul = 3
                                                 then "leading a horse with " & Which & " to the storehouse, to load for a hovel"
                                                 else "leading a horse with " & Which & " to a stockpile"),
                                when 33      => (case T.Phase is
                                                    when 7 | 9 | 10 => "taking the crock off " & Which,
                                                    when 8 | 11 => "taking stew from " & Which & " to the campfire",
                                                    when 1 | 2  => (if T.Haul = 3
                                                                    then "taking a load from the storehouse for " & Which
                                                                    else "taking a load off the stockpile for " & Which),
                                                    when 3 | 4  => "putting " & N_Of (M.Carried) & " " & Name (M.Carry)
                                                                   & " on " & Which,
                                                    when others => (if T.Haul = 3
                                                                    then "loading " & Which & " at the storehouse for a hovel"
                                                                    else "loading " & Which & " at a stockpile")),
                                when 34 | 35 => (if T.Haul = 4
                                                 then "leading a horse with " & Which & " to a hovel being built"
                                                 else "leading a horse with " & Which & " to the storehouse's staging"),
                                when 36      => (if T.Haul = 4
                                                 then (case T.Phase is
                                                          when 3 | 4  => "carrying " & N_Of (M.Carried) & " " & Name (M.Carry)
                                                                         & " from " & Which & " to a hovel",
                                                          when others => "unloading " & Which & " at a hovel")
                                                 else (case T.Phase is
                                                          when 3 | 4  => "taking " & N_Of (M.Carried) & " " & Name (M.Carry)
                                                                         & " from " & Which & " to the staging",
                                                          when others => "unloading " & Which & " at the storehouse's staging")),
                                when 37      => "turning " & Which & " about",
                                when 38      => "turning " & Which & " about at the end of the path",
                                when 39      => "leading a horse with " & Which & " on a little, to turn it about by hand",
                                when 45      => "taking a horse out of the shafts of " & Which & ", to turn it about",
                                when 46      => "leading a horse round " & Which & ", to turn it about",
                                when 47      => "going to the shafts of " & Which & ", to turn it about",
                                when 48      => "turning " & Which & " about by hand",
                                when 49      => "going back to the horse, " & Which & " turned about",
                                when 50      => "backing a horse into the shafts of " & Which & ", turned about",
                                when 51      => "fetching stew at the square for the lumber camp",
                                when 52      => (if T.Phase = 2 then "going back to the head of the horse"
                                                 elsif T.Phase = 1 then "putting the camp crock on " & Which
                                                 elsif M.Carried_Stew > 0 then "carrying the camp crock back to " & Which
                                                 else "returning to " & Which & " without stew"),
                                when others  => "leading a horse with " & Which & " home to the stable");
                  end if;
                  return (case T.Leg is
                             when 21      => "going for a horse to draw " & Which & " to the stable",
                             when 22 | 23 => "leading a horse to " & Which,
                             when 24      => "backing a horse into the shafts of " & Which,
                             when 25 | 26 | 29 => "leading a horse with " & Which & " to the stable",
                             when others  => "leading a horse out of the shafts in the stable");
               end;
            end if;
         end loop;
         return "leading a horse with "
                                & (if Leading_Horse (I) in 1 .. N_Horses and then Horses (Leading_Horse (I)).Cart = 2
                                   then "the kit cart" elsif Leading_Horse (I) in 1 .. N_Horses
                                   and then Horses (Leading_Horse (I)).Cart = 3 then "the baggage cart"
                                   elsif Leading_Horse (I) in 1 .. N_Horses
                                   and then Horses (Leading_Horse (I)).Cart = 1 then "the lord's cart"
                                   else "no cart") & " in to the camp";
      when To_Tow | Towing =>
         declare
            K : constant Positive := Tow_Cart (I);
         begin
            if Clearing (K) then
               return (if M.State = To_Tow then "going to move " else "pulling ")
                 & (if K = 3 then "the baggage cart" elsif K = 2 then "the kit cart" else "the lord's cart")
                 & " clear of the site";
            end if;
            return (if M.State = To_Tow then "going to pull the lord's cart" else "pulling the lord's cart to the stockpile");
         end;
      when At_Cart    => return "taking " & Name (Cart_Good (M)) & " from the lord's cart";
      when To_Carcass => return "going for the kill";
      when Lifting_Carcass => return "lifting the deer";
      when To_Verge =>
         return "carrying " & (if M.Carry = Carcass then "a deer" else "the " & EQ.Name (Bundle.Kind)) & " clear of the work";
      when Lowering_Load =>
         return "setting " & (if M.Carry = Carcass then "a deer" else "the " & EQ.Name (Bundle.Kind)) & " down by the work";
      when To_Butcher => return "carrying a deer home";
      when Butchering => return "butchering a deer";
      when Gathering =>
         if M.Fetch = Fish then
            return (if Lake_Collections.On_Ground (M) > 0 then "picking up a dropped catch"
                    else "lifting fish off the hooks");
         end if;
         return (case M.Fetch is
                    when Straw => (if M.Use_For = For_Bed then "cutting straw for its bed (" else "cutting straw ("),
                    when Stone => "gathering stone (",
                    when Vegetables => "pulling vegetables (",
                    when Apples => "picking apples (",
                    when Sticks => (if M.Use_For = For_Frame then "picking up deadwood (" else "picking up sticks ("),
                    when others => "drawing water (") & N_Of (M.Carried) & ")";
      when Idle | Strolling =>
         if AG.Held_By (Poles, I) > 0 then
            return Anglers.Status (I);
         elsif M.Why = Enough_Food and then M.Job = Hunter then
            declare
               H : constant Natural := Fisheries.Post_Of (I);
            begin
               if H /= 0 then
                  return Anglers.Waiting (H);
               end if;
            end;
         end if;
         if M.Why = Kit_Short and then M.Gear /= Needed (M) then
            if Bench_Order /= EQ.No_Project and then
              (for some P in EQ.Product => EQ.Output (P) = Next_Tool (M))
            then
               return "waiting for the carpenter to make " & EQ.Name (Next_Tool (M));
            end if;
            return "waiting for " & EQ.Name (Next_Tool (M));
         end if;
         if M.Role in Priest | Lord and then Visits.Activity (I) /= "" then
            return Visits.Activity (I);
         end if;
         if M.Job = Unassigned then
            return "waiting at the stake";
         end if;
         return (case M.Why is
                    when In_Conversation => "speaking",
                    when Kit_Short => "waiting for tools",
                    when Ingredients_Coming => "waiting for food on its way to the pot",
                    when No_Bush => "nothing to gather in reach",
                    when No_Room => (if M.Carry /= Nothing then "nowhere to put " & Name (M.Carry)
                                     elsif M.Job = Forester then "nowhere to put wood"
                                     else "the stockpiles are full"),
                    when No_Way  => "can't get there",
                    when No_Tree => "no trees to fell in reach",
                    when Enough_Wood => (if Chain_On then "enough wood in store" else "enough wood (the reserve is met)"),
                    when Nothing_To_Haul => "nothing to carry",
                    when No_Source => "no " & Name (M.Fetch) & " in reach",
                    when Stocks_Full => "the stocks are full",
                    when No_Prey =>
                       (if Lodges.Waiting_For_Ground then "waiting for the hunting lodge to be ready"
                        else "no deer to hunt in reach"),
                    when Herds_Breeding => "the deer near are left to breed: no herd has more than"
                                           & Natural'Image (Spare_Last),
                    when Herd_Settling => "letting the herd it shot at settle",
                    when Nearly_Full => "the stockpile is nearly full: nothing more brought in",
                    when Bushes_Taken => "the bushes near are being picked by others",
                    when Trees_No_Way => "can't get to the trees left in reach",
                    when Trees_Taken => "the trees left in reach are being felled by others",
                    when Trees_Spared => "only apple trees stand in reach, and they are spared",
                    when Trees_Further => "looking further off for a tree to fell",
                    when Enough_Meat => (if not Chain_On then "enough meat (the reserve is met)"
                                         elsif Spare_Unsalted_Deer then "saving deer until needed (no salt left)"
                                         elsif Food_Asking and then not Feeds (Meat) then "enough meat in store (and no cook to make food of it)"
                                         else "enough food and meat in store"),
                    when Rail_Full => "waiting for room on the meat rail",
                    when Deer_Spared => "the deer are spared",
                    when No_Camp => "no camp to cook at",
                    when Camp_Unbuilt => "the camp is not built yet",
                    when Pot_Full => "tending the fire (the pot is full)",
                    when Nothing_To_Cook => "nothing to cook",
                    when Winter_Bare => "nothing to gather in winter",
                    when Enough_Food => "enough food in store",
                    when Stock_Coming => "waiting for a load from the stockyard for " & Its_House,
                    when Log_Coming => (if Bench_Order in EQ.Thatch_Shed | EQ.Thatch_Store then "waiting for roofing straw"
                                        else "waiting for a log from the stockyard for " & Joiners_Work),
                    when Ladder_Coming => "waiting for a ladder from the stockyard for " & Its_House,
                    when Meal_Coming => "waiting for food from the stockyard",
                    when No_Timber => "no wood to build " & Its_House & " with",
                    when No_Thatch => "no straw to build " & Its_House & " with",
                    when No_Stone => "no stone to wall the ground of " & Its_House & " with",
                    when Nothing_Yet => "looking for work");
      when To_Drink  => return "going for a drink";
      when Drinking  => return "drinking water";
      when To_Eat    => return (if M.From_Pot then "going for stew" else "going to eat");
      when Eating    => return (if M.Seat = Dining_Seat then "eating stew at home"
                                elsif M.From_Pot then "eating stew" else "eating");
      when To_Bed    => return "going to sleep";
      when Hanging_Kit => return "hanging up " & EQ.Name (Bedside_Tool (M));
      when Reclaiming_Kit =>
         return (if M.Work < Rise_Time (M) then "getting up"
                 else "taking " & EQ.Name (Bedside_Tool (M)) & " off the shelf");
      when Sleeping  => return "asleep";
   end case;
   end Doing_Now;
   --  a cook with nothing to cook gathers
   function Now_Said return String is
     (if M.Job = Cook and then M.Use_For = For_Store
        and then M.State in To_Bush | Picking | To_Source | Gathering | To_Store | Storing
      then "nothing to cook: " & Doing_Now else Doing_Now);
begin
   if M.Is_Dead then
      return "dead, of hunger";
   elsif M.Lift_Tick > 0 then
      return (if M.State = To_Ladder then "taking down the ladder" else "setting the ladder against the eave");
   elsif Portable.Hand = I then
      return (case Portable.Phase is
                 when Seeking_Bay   => "going for the scaffold",
                 when Lifting_Bay   => "lifting the scaffold",
                 when Carrying_Bay  => "carrying the scaffold to the wall",
                 when Returning_Bay => "taking the scaffold back",
                 when Lowering_Bay  => "putting down the scaffold",
                 when others        => Now_Said);
   elsif M.Stage_Tick > 0 then
      return (if M.Stage_Tick <= Scaffold_Setup_Ticks then
                 (if M.State = Raising then "setting up the scaffold" else "packing the scaffold")
              elsif Scaffold_Walking (I) then
                 (if M.State = Raising then "stepping along the scaffold" else "returning to the scaffold ladder")
              elsif M.State /= Raising then "coming down the scaffold"
              elsif M.Stage_Tick < Stage_Length (M.Stage) then "climbing the scaffold"
              else "daubing from the scaffold");
   elsif Changing_Rungs (I) then
      return (if Climbing_To_Work (I) then "climbing to the eave" else "coming down the ladder");
   elsif M.Fends then
      return "fending for itself: " & Doing_Now;
   end if;
   if Needs_On and then M.State not in To_Eat | Eating | To_Bed | Sleeping | Bedside | To_Seat then
      if M.Fed <= 0.0 then
         return "starving: " & Now_Said;
      elsif M.Fed < Hungry_At then
         return "hungry: " & Now_Said;
      end if;
   end if;
   return Now_Said;
end Status;
