with Castle.Caravan;
with Castle.Equipment;
with Castle.Piles;
with Castle.Workrooms;
with Castle.Actions;
with Castle.Arable;
with Castle.Bodies;
with Castle.Climate;
with Castle.Colony; use Castle.Colony;
with Castle.Deer;
with Castle.Goods;
with Castle.Fishing_Banks;
with Castle.Fishing_Grounds;
with Castle.Hunting_Grounds;
with Castle.Deer_Sight;
with Castle.Text;   use Castle.Text;
with Castle.Buildings;  use type Castle.Buildings.Building_Kind;

package body Castle.Views is

   package EQ renames Castle.Equipment;
   use type EQ.Room_Stage;
   package WR renames Castle.Workrooms;
   use type WR.Eave;

   function Percent (F : Float) return String is (Img (Integer (100.0 * F)) & " %");

   procedure Add (S : in out Sheet; Name, Value : String; Shade : Tone := Plain; Bar : Float := -1.0;
                  Known : Boolean := True) is
   begin
      if S.N < Max_Rows then
         S.N := S.N + 1;
         S.Rows (S.N) := (Name => To_Line (Name), Value => To_Line (Value), Shade => Shade, Bar => Bar,
                          Known => Known);
      else
         S.Lost := S.Lost + 1;
      end if;
   end Add;

   function Learns_Text (Aptitude : Float) return String is ("learns x" & Img (Aptitude, 1));

   --  The skills of a person's sheet (see the spec).
   procedure Add_Skills (S : in out Sheet; V : Person_View) is
      Own   : constant Boolean := Has_Skill (V.Job);
      Shown : array (Skill_Kind) of Boolean := [others => False];

      --  "gathering 31 %, hunting 18 %": the best of the rest, best first
      function The_Rest (Left : Natural) return String is
         Best : Float := Skill_Shown;
         Pick : Skill_Kind := Skill_Kind'First;
         Any  : Boolean := False;
      begin
         if Left = 0 then
            return "";
         end if;
         for K in Skill_Kind loop
            if not Shown (K) and then V.Level (K) >= Best then
               Best := V.Level (K);
               Pick := K;
               Any := True;
            end if;
         end loop;
         if not Any then
            return "";
         end if;
         Shown (Pick) := True;
         declare
            This : constant String := Castle.Actions.Skill_Word (Pick) & " " & Castle.Actions.Level_Shown (V.Level (Pick));
            Rest : constant String := The_Rest (Left - 1);
         begin
            return This & (if Rest = "" then "" else ", " & Rest);
         end;
      end The_Rest;

      function Apt_List (From : Skill_Kind) return String is
         Rest : constant String := (if From = Skill_Kind'Last then "" else Apt_List (Skill_Kind'Succ (From)));
      begin
         if V.Aptitude (From) >= Apt_From then
            return Castle.Actions.Skill_Word (From) & (if Rest = "" then "" else ", " & Rest);
         end if;
         return Rest;
      end Apt_List;
   begin
      if Own then
         declare
            K : constant Skill_Kind := Job_Skill (V.Job);
         begin
            Shown (K) := True;
            --  ("Woodcraft: 7, apprentice, learns x1.2"; with the rule off "Forestry: 36 %, learns x1.2")
            Add (S, Castle.Actions.Skill_Shown (K),
                 Castle.Actions.Level_Shown (V.Level (K))
                 & (if Castle.Actions.Rank_Shown (V.Level (K)) = "" then ""
                    else ", " & Castle.Actions.Rank_Shown (V.Level (K)))
                 & ", " & Learns_Text (V.Aptitude (K)),
                 Bar => V.Level (K),
                 Shade => (if V.Aptitude (K) >= Apt_From then Good elsif V.Aptitude (K) < Slow_Below then Dim
                           else Plain));
         end;
      end if;
      declare
         Rest : constant String := The_Rest (Other_Skills);
         Apt  : constant String := Apt_List (Skill_Kind'First);
      begin
         if Rest /= "" then
            Add (S, (if Own then "Other skills" else "Skills"), Rest);
         end if;
         Add (S, "Apt at", (if Apt = "" then "nothing in particular" else Apt),
              Shade => (if Apt = "" then Dim else Plain));
      end;
   end Add_Skills;

   --  "30 berries", "a log", "3 logs", "a deer".
   function Load_Text (K : Item_Kind; N : Natural) return String is
     (case K is
         when Nothing => "nothing",
         when Wood    => (if N = 1 then "a log" else Img (N) & " logs"),
         when Carcass => "a deer",
         when Sticks  => "an armful of sticks",
         when Hide    => (if N = 1 then "a hide" else Img (N) & " hides"),
         when Ladder  => (if N = 1 then "a ladder" else Img (N) & " ladders"),
         when others  => Img (N) & " " & Castle.Actions.Thing_Word (K));

   --  "30 berries, a log": the kinds there is any of.
   function List (P : Per_Kind) return String is
      function From (K : Item_Kind) return String is
        ((if P (K) > 0 then Load_Text (K, P (K)) else "")
         & (if K = Item_Kind'Last then ""
            else (declare
                     Rest : constant String := From (Item_Kind'Succ (K));
                  begin
                     (if P (K) > 0 and then Rest /= "" then ", " else "") & Rest)));
   begin
      return From (Item_Kind'First);
   end List;

   function Any (P : Per_Kind) return Boolean is (for some K in Item_Kind => P (K) > 0);

   function Is_Fisher_Lot (Z : Natural) return Boolean is
     (Z > 0 and then Fisheries.Shore."=" (Fisheries.Site_At (Z).Result, Fisheries.Shore.Suitable));

   --  Show each resident (For_Whom) their own home, including the middle berths.
   function House_Name (H : Positive; For_Whom : Natural := 0) return String is
      V : constant House_View := House_At (H);
   begin
      return (if V.Kind = Castle.Buildings.Storehouse then "the storehouse"
              elsif V.Kind = Castle.Buildings.Granary then "the granary"
              elsif Is_Fisher_Lot (V.Zone) then "the fisher's hut"
              elsif H = Carpenter_House then "the carpenter's house"
              elsif For_Whom > 0 and then Home_Of (For_Whom) = H then "its own hovel"
              elsif V.Owner = 0 then "a hovel"
              else Name_Of (V.Owner) & "'s hovel");
   end House_Name;

   ------------------------------------------------------------------ a person

   function Person (I : Positive) return Sheet is
      use type Castle.Bodies.Sex_Kind;
      V : constant Person_View := Castle.Colony.Person (I);
      G : constant Castle.Bodies.Genome := Genome_Of (I);
      S : Sheet;
      function Kin (J : Positive := 1) return String is
      begin
         if J > Members then
            return "";
         elsif J = I or else Household_Of (J) /= Household_Of (I) then
            return Kin (J + 1);
         end if;
         declare
            More : constant String := Kin (J + 1);
         begin
            return Name_Of (J) & (if Dead (J) then " (died)" else "") & (if More = "" then "" else ", " & More);
         end;
      end Kin;
   begin
      S.Title := To_Line (Name_Of (I));
      S.Note := To_Line
        ((if V.Child then (if G.Sex = Castle.Bodies.Male then "a boy" else "a girl")
          elsif G.Sex = Castle.Bodies.Male then "a man" else "a woman")
         & " of " & Img (Integer (Float'Floor (G.Age))) & (if V.Elder then ", an elder" else ""));
      if Household_Of (I) > 0 then
         declare
            Others_At_Home : constant String := Kin;
         begin
            Add (S, "Household", (if Others_At_Home = "" then "on their own" else Others_At_Home));
         end;
      end if;
      if Role_Of (I) in Worker_Role then
         Add (S, "Job", Castle.Actions.Job_Shown (V.Job));
         Add (S, "Directed by",
              (if V.Director = The_Player then "you"
               elsif V.Director in 1 .. Members then Name_Of (V.Director)
               elsif V.Job = Unassigned then "no one" else "no one: its own choice"),
              Shade => (if V.Director = No_One then Dim else Plain));
      else
         Add (S, "Role", (if V.Child then "child" elsif Role_Of (I) = Priest then "priest" else "lord"));
         if May_Ask_Counsel (I) then
            Add (S, "Counsel", "Right-click to ask");
         end if;
      end if;
      Add (S, "Doing", Status (I), Shade => (if V.Dead or else V.Starving or else V.Fending then Bad else Plain));
      Add (S, "Carrying",
           (if V.Carried = 0 then "nothing" else Load_Text (V.Carrying, V.Carried))
           & (if V.Grain > 0 then ", " & Img (V.Grain) & " grain" else ""),
           Shade => (if V.Carried = 0 then Dim else Plain));
      if V.Zone in 1 .. Zone_Count then
         Add (S, "In", (case Zone_At (V.Zone).Kind is
                           when Camp_Zone => "the camp", when Stockpile_Zone => "a stockpile",
                           when Habitation_Zone => "the housing", when Fisher_Zone => "the fisher's hut",
                           when Stable_Zone => "the stable"));
      end if;
      if V.Trade = Builder and then V.Site in 1 .. House_Count then
         Add (S, "Trade", Castle.Actions.Trade_Shown (Builder) & ", at " & House_Name (V.Site, I));
      elsif V.Trade = As_Stockman then
         Add (S, "Trade", Castle.Actions.Trade_Shown (As_Stockman) & ", keeping the storehouse");
      elsif V.Trade = As_Carpenter then
         Add (S, "Trade", Castle.Actions.Trade_Shown (As_Carpenter) & ", making the storehouse's shelves and barrels");
      elsif V.Trade = As_Stockhand then
         Add (S, "Trade", Castle.Actions.Trade_Shown (As_Stockhand) & ", bringing the stockpiles' goods to the storehouse");
      end if;
      if House_Count > 0 and then not V.Dead then
         Add (S, "Home", (if V.Housed then "a hovel of its own, drawn by lot" else "none yet: it sleeps by the fire"),
              Shade => (if V.Housed then Plain else Dim));
      end if;
      if Beds and then not V.Dead and then (V.Housed or else Has_Camp) then
         Add (S, "Bed", (if V.Has_Bed then (if V.Housed then "of straw, in its hovel" else "of straw, by the fire")
                         elsif V.Housed then "none yet: it sleeps on its floor" else "none yet: it sleeps on the ground"),
              Shade => (if V.Has_Bed then Plain else Dim));
      end if;
      if V.Cold then
         Add (S, "Cold", "no fire burning near", Shade => Bad);
      end if;
      if Skills and then not V.Dead then
         Add_Skills (S, V);
      end if;
      if not V.Dead and then Needs then
         Add (S, "Fed", Percent (V.Fed), Bar => V.Fed, Known => False,
              Shade => (if V.Starving then Bad elsif V.Hungry then Dim else Good));
         Add (S, "Mood", Percent (V.Mood), Bar => V.Mood, Known => False,
              Shade => (if V.Mood < 0.4 then Bad else Good));
      end if;
      return S;
   end Person;

   function Calendar_Date (Day : Float) return String is
      use Castle.Climate;
      Name : constant String := (case Season_Of (Day) is
                                  when Spring => "Spring", when Summer => "Summer",
                                  when Autumn => "Autumn", when Winter => "Winter");
   begin
      return Name & ", day" & Day_Of_Season (Day)'Image;
   end Calendar_Date;

   --  A second request repeats what the priest heard on his visit, even
   --  if the household has eaten or moved in the meantime.
   function Counsel_Text return String is
      Word : constant Counsel_View := Counsel;
      No_Report : constant String := "I have no recent word from the households.";
   begin
      case Word.Stage is
         when No_Word => return No_Report;
         when On_Rounds =>
            return "The priest will bring word from a household.";
         when Returning_Word =>
            return "The priest is on his way back to the lord.";
         when No_Contact =>
            return "The priest could not finish his rounds. Try again tomorrow.";
         when Word_Ready =>
            if Word.Witness not in 1 .. Members then
               return No_Report;
            end if;
            return Calendar_Date (Float (Word.Day mod Castle.Climate.Days_Per_Year)) & ". " & Name_Of (Word.Witness)
              & (case Word.Need is
                    when Empty_Stomach => " was hungry. Check the cook's supplies at the square.",
                    when Bare_Bed      => " had no straw bed. Check the straw supply for bedding.",
                    when At_Camp_Bed   => " had no house yet. Mark housing along a path.",
                    when Under_Roof    => " had a home. Ask me again tomorrow.");
      end case;
   end Counsel_Text;

   function Job_Label (I : Positive) return String is
      V : constant Person_View := Castle.Colony.Person (I);
   begin
      case Role_Of (I) is
         when Priest => return "Priest";
         when Lord => return "Lord";
         when Young_Child => return "Child";
         when Worker_Role => null;
      end case;
      --  (the names: Castle.Actions, "Document_Names")
      return (case V.Trade is
                 when Builder | As_Stockman | As_Carpenter | As_Stockhand | As_Fisher =>
                    Castle.Actions.Trade_Shown (V.Trade),
                 when No_Trade     =>
                   (if Is_Builder (I)                         --  (set to building, with no house to build just now)
                    then Castle.Actions.Trade_Shown (Builder)
                    else Castle.Actions.Job_Shown (V.Job)));
   end Job_Label;

   ------------------------------------------------------------------ a zone

   function Cart (K : Positive := 1) return Sheet is
      C : constant Cart_View := (if K <= Cart_Count then Castle.Colony.Cart_Of (K) else Castle.Colony.Cart);
      Trip : constant Cart_Report := Report_On_Cart (if K <= Cart_Count then K else 1);
      S : Sheet;

      procedure Journey is
      begin
         if C.Loads > 0 then
            Add (S, "Cargo", Img (C.Loads) & (if C.Loads = 1 then " load" else " loads"));
         end if;
         for Kind in Item_Kind loop
            if Trip.Goods (Kind) > 0 then
               Add (S, "On board", Img (Trip.Goods (Kind)) & " " & Name (Kind));
            end if;
         end loop;
         if Trip.Stew > 0 then
            Add (S, "Crock", Img (Trip.Stew) & " stew");
         end if;
         if Trip.In_Hand > 0 then
            Add (S, "Crock", Img (Trip.In_Hand) & " stew with " & Name_Of (Trip.Handler));
         end if;
         if Trip.Action /= No_Task then
            Add (S, "Handling", Name_Of (Trip.Handler));
            Add (S, (if Trip.Action in Load_Cart .. Serve_Camp then "Work" else "Turn"),
                 (case Trip.Action is
                     when Load_Cart       => "loading the cart",
                     when Unload_Cart     => "unloading the cart",
                     when Fetch_Crock     => "fetching stew at the square",
                     when Bring_Crock     => (if Trip.In_Hand > 0 then "bringing back the camp crock"
                                              else "returning without stew"),
                     when Back_To_Team    => "returning to the horse's head",
                     when Take_Crock      => "collecting the crock from the bed",
                     when Meal_Break      => "eating stew beside the campfire",
                     when Serve_Camp      => "taking stew to the campfire",
                     when Turn_There      => "turning in place",
                     when Turn_At_End     => "turning at the end of the path",
                     when Seek_Room       => "moving on to find room to turn",
                     when Unhitch         => "unhitching the horse",
                     when Lead_Round      => "leading the horse round the cart",
                     when Take_Shafts     => "walking to the shafts",
                     when Swing_By_Hand   => "turning the cart about by hand",
                     when Return_To_Horse => "going back to the horse",
                     when Hitch_Again     => "backing the horse into the shafts",
                     when No_Task         => ""));
         elsif C.Towed and then C.Horse > 0 and then C.By = 0 then
            Add (S, "Waiting", "for a handler", Shade => Dim);
         elsif C.Towed and then C.Horse > 0 and then not Castle.Colony.Horse (C.Horse).In_Hand then
            Add (S, "Waiting", "for " & Name_Of (C.By) & " to reach the horse");
         elsif C.Towed and then C.By > 0 then
            Add (S, "Moving", (if C.Horse > 0 then "horse led by " else "pulled by ") & Name_Of (C.By));
         elsif C.Kit or else Long_Bed (K) then
            Add (S, "Stands", "where it was set down", Shade => Dim);
         elsif Cart_Pull then
            Add (S, "Stands", (if Cart_In_Stockpile then "in a stockpile" else "waiting for a place in a stockpile"),
                 Shade => (if Cart_In_Stockpile then Plain else Dim));
         end if;
      end Journey;
   begin
      if K in 2 .. Cart_Count and then Full_Caravan then
         S.Title := To_Line (if C.Kit then "The kit cart" else "The baggage cart");
         S.Note := To_Line (if not C.Kit then "Long pole racks, removed after pitching"
                            else "The kitchen and village tools");
         if Opening_Packs (K) then
            if C.Kit then
               declare
                  use Castle.Caravan;
                  R : constant Rack_View := Rack_Work;
                  Loads : Natural := 0;
               begin
                  for Present of R.On_Bed loop
                     if Present then
                        Loads := Loads + 1;
                     end if;
                  end loop;
                  Add (S, "Tool rack",
                       (if Loads = 0 then "last load on its way"
                        else Img (Loads) & (if Loads = 1 then " load left" else " loads left")));
                  if C.Towed and then R.On_Bed (Pail_1) then
                     Add (S, "Holds", "tool chest, pot, buckets, fishing gear");
                     if Drinking_Water then
                        Add (S, "Cask", "empty, filled at the square");
                     end if;
                  elsif R.Shipment.Hand /= 0 then
                     Add (S, "Unloading", Name_Of (R.Shipment.Hand));
                  end if;
               end;
            else
               Add (S, "Camp", "7 tents and 27 personal bundles");
               Add (S, "Poles", "2.48 m sections under rope");
            end if;
         else
            Add (S, "Camp gear", "unpacked", Shade => Dim);
         end if;
         Journey;
         return S;
      end if;
      if C.Kit then
         --  (the kit cart, the arrival's: what it carries is no thing in the stores yet)
         S.Title := To_Line ("The kit cart");
         S.Note := To_Line ("the opening jobs' tools, sent with the band");
         if C.Here then
            Add (S, "Holds", "a chest, a bundle of tools, the pot, two buckets", Shade => Dim);
            Journey;
         end if;
         return S;
      end if;
      S.Title := To_Line ("The lord's cart");
      S.Note := To_Line ("what the band was sent out with");
      if not C.Here then
         return S;
      end if;
      Add (S, "Salt", (if C.Salt = 0 then "none left" else Img (C.Salt) & " lb"),
           Shade => (if C.Salt = 0 then Bad else Plain));
      Add (S, "In the stores", (if Stored (Salt) = 0 then "none" else Img (Stored (Salt)) & " lb"),
           Shade => (if Stored (Salt) = 0 then Dim else Plain));
      Add (S, "Cures", Img (Integer'(Lb_Per_Salt)) & " lb of meat to the pound", Shade => Dim);
      for K in Cart_Provision loop
         if C.Stores (K) > 0 then
            Add (S, Castle.Colony.Name (K), Img (C.Stores (K)));
         end if;
      end loop;
      Journey;
      if Deer_Salted + Deer_Unsalted > 0 then
         Add (S, "Deer salted", Img (Deer_Salted) & " of " & Img (Deer_Salted + Deer_Unsalted));
      end if;
      declare
         V : constant Fresh_View := Fresh_Meat;
      begin
         if V.Oldest_Tick > 0 then
            Add (S, "Fresh meat", Img (V.Stored + V.Carried + V.Aboard) & " of " & Img (Hanging_Room)
                 & " lb, oldest " & Img ((Ticks - V.Oldest_Tick) / (60 * Tick_Hz)) & " h");
         end if;
      end;
      if Meat_Lost > 0 then
         Add (S, "Meat lost unsalted", Img (Meat_Lost) & " lb", Shade => Bad);
      end if;
      return S;
   end Cart;

   function Room_Progress (H : Positive) return String is
     (case Room_Of (H) is
         when EQ.Open_Shop => "covered trestle ready",
         when EQ.Requested => "partition needs a log",
         when EQ.Screen_Log => "partition log on site",
         when EQ.Screened => "doorway needs a log",
         when EQ.Passage_Log => "doorway log on site",
         when EQ.Partitioned => "timber rack needs a log",
         when EQ.Rack_Log => "rack log on site",
         when EQ.Racked => "shutters need a log",
         when EQ.Shutter_Log => "shutter log on site",
         when EQ.Enclosed => "timber rack " & Img (Rack_Logs (H)) & " of " & Img (EQ.Rack_Count'Last));

   function Shed_Progress (H : Positive) return String is
     (if not Shed_Access (H) then "needs level access" else (case Shed_Of (H) is
         when Castle.Equipment.Bare => "frame needs a log",
         when Castle.Equipment.Frame_Log => "frame log on site",
         when Castle.Equipment.Framed => "trestle needs a log",
         when Castle.Equipment.Trestle_Log => "trestle log on site",
         when Castle.Equipment.Equipped => "roof needs a sheaf",
         when Castle.Equipment.Roof_Straw => "thatch on site",
         when Castle.Equipment.Covered => Room_Progress (H)));

   procedure List_Furniture (S : in out Sheet; H : Positive) is
      use type EQ.Project;
      T : constant Table_View := Table_Delivery;
      Loose : constant Boolean := H = Storehouse and then T.Phase /= No_Bundle
        and then T.Home = 0 and then T.Source = 0 and then T.From_Store = 0 and then T.To_Store = 0;
      function Location return String is
        (if T.Hand = 0 then "awaiting pickup"
         elsif T.Phase in Carrying_Table | Stowing then "being moved by " & Name_Of (T.Hand)
         else "being collected by " & Name_Of (T.Hand));
   begin
      if H = Storehouse then
         Add (S, "Furniture", (if Furniture_Reserve then "keep one spare of each" else "on request"));
      end if;
      if Finished_Rack (H).Ready then
         for K in EQ.Household_Piece loop
            Add (S, Capital (EQ.Name (K)),
                 (if T.Kind = K and then T.To_Store = H then "arriving with " & Name_Of (T.Hand)
                  elsif T.Kind = K and then T.From_Store = H then "reserved for " & Name_Of (T.Hand)
                  elsif Loose and then T.Kind = K then Location
                  elsif Furniture_Store (K) = H then "1 in store" else "none"));
         end loop;
      else
         Add (S, "Furniture rack", "waiting for shelves", Shade => Dim);
         if Loose and then T.Kind in EQ.Household_Piece then
            Add (S, Capital (EQ.Name (T.Kind)), Location);
         end if;
      end if;
      if Fisheries.Present or else Furniture_Store (EQ.Make_Smoking_Rack) = H
        or else (T.Kind = EQ.Make_Smoking_Rack and then T.Phase /= No_Bundle)
      then
         Add (S, "Smoking rack",
              (if T.Kind = EQ.Make_Smoking_Rack and then T.To_Store = H then "arriving with " & Name_Of (T.Hand)
               elsif T.Kind = EQ.Make_Smoking_Rack and then T.From_Store = H then "reserved for " & Name_Of (T.Hand)
               elsif Loose and then T.Kind = EQ.Make_Smoking_Rack then Location
               elsif Furniture_Store (EQ.Make_Smoking_Rack) = H then "1 in store"
               elsif not Finished_Rack (H, EQ.Make_Smoking_Rack).Ready then "waiting for shelves" else "none"));
      end if;
   end List_Furniture;

   function Logs (N : Natural) return String is
     (Img (N) & (if N = 1 then " log" else " logs"));

   function Forest_Work (F : Forest_View) return String is
     (if F.Cutting + F.Incoming > 0 then Img (F.Cutting) & " cutting, " & Img (F.Incoming) & " inbound"
      elsif F.Open then "taking logs" else "no open drop");

   --  A job may need more logs in store even after the cutters have
   --  met the target. Felled timber still has to be brought home.
   procedure List_Timber (S : in out Sheet; V : Timber_Request; Local : Boolean := False) is
      use type EQ.Project;
   begin
      if V.Queued in EQ.Furniture then
         Add (S, "Queued", Capital (EQ.Name (V.Queued)) & " after "
              & (if V.Order = EQ.No_Project then "timber return" else EQ.Name (V.Order)));
      end if;
      if V.Order = EQ.No_Project or else (V.Hold = No_Hold and then (V.Due = 0 or else Local)) then
         return;
      end if;
      Add (S, (if V.Hold = No_Hold then "Workshop" else "Waiting"),
           Capital (EQ.Name (V.Order)) & (if V.Due = 0 then "" else " needs " & Logs (V.Due)));
      case V.Hold is
         when No_Hold => null;
         when Blocked_Trestle => Add (S, "Access", "no room at the trestle", Bad);
         when Missing_Carpenter => Add (S, "Trade", "no carpenter", Bad);
         when Fitting_First =>
            Add (S, "First", (case V.Ahead is
                                when Meat_Barrel => "meat barrel",
                                when Water_Barrel => "water barrel",
                                when others => "shelf") & " at the storehouse");
         when Short_Stock | Fill_Rack =>
            Add (S, "In stores", Img (V.Free) & " free, " & Logs (V.Short) & " short", Bad);
            if V.Order in EQ.Furniture then
               Add (S, "Set aside", Img (V.Fire) & " camp, "
                    & (if V.Building = 0 then "" else Img (V.Building) & " building, ")
                    & Img (Wood_Reserve) & " reserve");
            elsif V.Hold = Fill_Rack then
               Add (S, "Set aside", Img (V.Fire) & " for camp, " & Img (EQ.Rack_Count'Last) & " for tools");
            end if;
      end case;
   end List_Timber;

   procedure List_Logging (S : in out Sheet; G : Good_View) is
      F : constant Forest_View := Timber_Source;
      Fell : constant Natural := Integer'Max (0, G.High - G.Have);
      Lying : constant Natural := Logs_Lying;
      In_Hand : constant Natural := G.Have - Stored (Wood) - Lying;
   begin
      if Lying + In_Hand > 0 then
         Add (S, "Outside stores", Img (Lying) & " felled, " & Img (In_Hand) & " carried");
      end if;
      if G.Asked and then G.Makers = 0 then
         Add (S, "Logging", "no " & Castle.Actions.Jobs_Shown (Forester), Bad);
      elsif G.Asked and then not Room_For_Logging then
         Add (S, "Logging", "waiting for storage space", Bad);
      elsif G.Asked and then Demand_Chain and then Fell > 0 then
         Add (S, "Logging", Logs (Fell) & " to reach " & Img (G.High));
      elsif Lying + In_Hand > 0 then
         Add (S, "Logging", (if Lying > 0 then "logs awaiting pickup" else "logs in transit"));
      else
         Add (S, "Logging", (if G.Asked then "wood requested" else "no more cutting requested"));
      end if;
      if F.Zone /= 0 then
         Add (S, "Lumber yard " & Img (F.Zone), Forest_Work (F));
      else
         Add (S, "Forest", "nearby woods, no open yard", Dim);
      end if;
   end List_Logging;

   procedure List_Fields (S : in out Sheet; Z : Positive; V : Zone_View) is
      package A renames Castle.Arable;
      use type A.Plan;
      Limit : constant A.Number := Farm_Groups (Z) * A.Strips_Per_Group;
      Marked : array (1 .. Limit) of Boolean;
      Task_At : array (1 .. Limit) of A.Plan;
      Near_Water : Line;
      Count, Area, Wet, Dressed : Natural := 0;
      Partial : Boolean := False;

      procedure Append (List : in out Line; N : A.Number) is
      begin
         List := To_Line (Str (List) & (if List.N = 0 then "" else ", ") & Img (N));
      end Append;
   begin
      for N in 1 .. Limit loop
         declare
            F : constant A.Strip := Field_At (Z, N);
         begin
            Marked (N) := A.Marked (F);
            if Marked (N) then
               Count := Count + 1;
               Area := Area + A.Area (F);
               for Bay in 1 .. F.Bays loop
                  if F.Dressed (Bay) then
                     Dressed := Dressed + 1;
                  end if;
               end loop;
               Task_At (N) := Field_Work (Z, N);
               case A.Coverage (F) is
                  when A.All_Bays =>
                     Wet := Wet + 1;
                     Append (Near_Water, N);
                  when A.Part =>
                     Partial := True;
                  when A.Rainfed =>
                     null;
               end case;
               if Limit = A.Strips_Per_Group then
                  Add (S, "Strip " & Img (N), A.Advice (Task_At (N)) &
                       (case A.Coverage (F) is
                           when A.Part => ", part wet", when A.All_Bays => ", near water", when A.Rainfed => ", rainfed"));
               end if;
            end if;
         end;
      end loop;
      if Dressed > 0 then
         Add (S, "Manured", Img (Dressed * A.Area_Per_Bay) & " sq m for the next crop");
      end if;
      Add (S, "New strips", "up to " & Img (Castle.Actions.Strip_Limit_M (Long_Strips (Z))) & " m");
      if Limit > A.Strips_Per_Group then
         Add (S, "Survey", Img (Count) & " of " & Img (Limit) & " strips");
         if Count > 0 then
            Add (S, "Field area", Img (Area) & " sq m" & (if Partial then ", mixed"
                                                         elsif Wet = 0 then ", rainfed"
                                                         elsif Wet = Count then ", near water" else ""));
            if Wet in 1 .. Count - 1 then
               Add (S, "Near water", (if Wet = 1 then "Strip " else "Strips ") & Str (Near_Water));
            end if;
         end if;
      end if;
      if Count < Limit then
         Add (S, "Fields", (if V.Holds (Seed_Grain) + V.Holds (Vegetable_Seed) = 0 then "Waiting for seed"
                            elsif Count = 0 then "Looking for open ground" else "Looking for more ground"), Dim);
      end if;
      --  A large farm usually has three jobs in hand. Keep the strip
      --  numbers visible and separate those waiting on a different job.
      if Limit > A.Strips_Per_Group then
         for I in 1 .. Limit loop
            if Marked (I) then
               declare
                  Numbers : Line;
                  N : Natural := 0;
               begin
                  for J in I .. Limit loop
                     if Marked (J) and then Task_At (J) = Task_At (I) then
                        Append (Numbers, J);
                        Marked (J) := False;
                        N := N + 1;
                     end if;
                  end loop;
                  Add (S, (if N = 1 then "Strip " else "Strips ") & Str (Numbers), A.Advice (Task_At (I)));
               end;
            end if;
         end loop;
      end if;
   end List_Fields;

   --  Count households across the settlement. A street's own free
   --  frontage and a family's spare bedding answer different questions.
   procedure Town_Housing (S : in out Sheet) is
      Plan : constant Housing_Outlook := Housing_Now;
      function Households (N : Natural) return String is
        (Img (N) & (if N = 1 then " household" else " households"));
   begin
      Add (S, "Town housing", Households (Plan.Waiting) & " waiting",
           Shade => (if Plan.Waiting = 0 then Good else Plain));
      Add (S, "Town plans", Img (Plan.Under_Way) & (if Plan.Under_Way = 1 then " place" else " places")
           & " under way, " & Img (Plan.Plots) & (if Plan.Plots = 1 then " plot left" else " plots left"));
      if Plan.Missing > 0 then
         if Plan.At_Limit then
            Add (S, "Housing limit", Households (Plan.Missing) & " beyond the plot limit", Shade => Bad);
         else
            Add (S, "Need plots", Households (Plan.Missing) & ". Add a row by a path", Shade => Bad);
         end if;
      end if;
   end Town_Housing;

   function Zone (Z : Positive) return Sheet is
      V : constant Zone_View := Zone_At (Z);
      S : Sheet;
      Size : constant String :=
        "zone " & Img (Z) & ": " & Img (V.Along, 0) & " x " & Img (V.Across, 0) & " m";

      --  List only kinds that workers can carry in this build.
      function New_Loads (K : Item_Kind) return String is
         Rest : constant String := (if K = Item_Kind'Last then "" else New_Loads (Item_Kind'Succ (K)));
      begin
         if Castle.Goods.Accepts (V.Purpose, K) then
            return Castle.Actions.Thing_Shown (K) & (if Rest = "" then "" else ", " & Rest);
         end if;
         return Rest;
      end New_Loads;
   begin
      case V.Kind is
         when Stockpile_Zone =>
            S.Title := To_Line ((if V.Yard then "Stockyard" else Castle.Actions.Pile_Shown (V.Purpose)));
            S.Note := To_Line (Size);
            if V.Purpose /= No_Purpose and then Node_Stores and then not (Stores_Moved or V.Leaving) then
               Add (S, "New loads", New_Loads (Item_Kind'First));
            end if;
            Add (S, "Cells", Img (V.Cells) & ", " & Img (V.In_Use) & " in use");
            if V.Purpose = Hunting_Lodge and then not V.Leaving then
               declare
                  R : constant Castle.Hunting_Grounds.Report := Hunt_At (Z);
                  Lead, Out_Now : Natural := 0;
                  Progress : Hunt_Phase := Off_Hunt;
               begin
                  --  Name the hunter furthest along and count the others.
                  --  Once a deer is down its carrier has no lodge.
                  for I in 1 .. Members loop
                     declare
                        Trip : constant Hunt_View := Hunt_Of (I);
                     begin
                        if Trip.Lodge = Z then
                           Out_Now := Out_Now + 1;
                           if Lead = 0 or else Trip.Phase > Progress then
                              Lead := I;
                              Progress := Trip.Phase;
                           end if;
                        end if;
                     end;
                  end loop;
                  Add (S, "Game in reach", Img (R.In_Reach) & " deer, " & Img (R.Fawns)
                       & (if R.Fawns = 1 then " fawn" else " fawns"));
                  Add (S, "Hunting", (if not V.Built then "Preparing the ground"
                                       else Castle.Hunting_Grounds.Feedback (R.Status)));
                  if Lead > 0 then
                     Add (S, "Hunter", Name_Of (Lead)
                          & (case Progress is
                                when Visiting_Lodge => " walking here",
                                when Scouting => " scouting for deer",
                                when In_Pursuit => " going after deer",
                                when Bow_Drawn => " drawing the bow",
                                when others => "")
                          & (if Out_Now = 1 then ""
                             else ", " & Img (Out_Now - 1) & " more hunter" & (if Out_Now = 2 then "" else "s") & " out"));
                  end if;
                  Add (S, "Spare", "Last " & Img (Integer (Spare_Last)) & " in each family");
               end;
            end if;
            if V.Purpose = Orchard and then not V.Leaving and then Node_Stores then
               declare
                  O : constant Orchard_View := Orchard_At (Z);
                  H : constant Apiary_View := Apiary_At (Z);
               begin
                  Add (S, "Apple trees", Img (O.Standing) & " within " & Img (Integer (Orchard_Reach_M)) & " m");
                  Add (S, "Spring planting", Img (O.Set_Out) & " planted this year, " & Img (O.Young) & " young");
                  Add (S, "Harvest", (if O.Standing = 0 then "Plant from spare apples"
                                      elsif O.Standing = O.Young then "Trees too young for fruit"
                                      elsif not O.In_Season then "From late summer"
                                      elsif O.Ripe = 0 then "Picked clean"
                                      elsif not V.Built then "Finish the stockpile first"
                                      elsif O.Picking > 0 then Img (O.Picking) & " picking, " & Img (O.Ripe) & " ripe"
                                      elsif not O.Has_Room then "Make room for a basket"
                                      else Img (O.Ripe) & " apples to pick"));
                  if H.Ordered then
                     Add (S, "Apiary", Apiary_Needs (Z));
                     Add (S, "Skeps", Img (H.Occupied) & " occupied, " & Img (H.Cut) & " cut this year");
                     Add (S, "Comb", Img (V.Holds (Honey)) & " honey, " & Img (V.Holds (Wax)) & " wax");
                  else
                     Add (S, "Keep bees here", "One log, two sheaves per skep");
                  end if;
               end;
            end if;
            if V.Purpose = Farmstead and then not V.Leaving and then Node_Stores then
               Add (S, "For sowing", Img (V.Holds (Seed_Grain)) & " grain, " & Img (V.Holds (Vegetable_Seed))
                    & " vegetable seed");
               if Farm_Groups (Z) > 0 then
                  List_Fields (S, Z, V);
               end if;
            end if;
            if V.Purpose = Lumber_Yard and then not V.Leaving then
               declare
                  F : constant Forest_View := Forest_At (Z);
                  G : constant Good_View := Demand_For (Wood);
               begin
                  Add (S, "Logging", Forest_Work (F));
                  Add (S, "Timber", Logs (F.Stock) & ", " & Img (F.Outgoing) & " claimed");
                  if G.Asked and then Demand_Chain then
                     Add (S, "All stores", Img (G.Have) & " of " & Logs (G.High) & " wanted");
                  end if;
                  List_Timber (S, Workshop_Request);
               end;
            end if;
            if V.Overflow > 0 then
               Add (S, "Overflow", Img (V.Overflow) & ", " & Img (V.Over_In_Use) & " in use");
            end if;
            --  (its ground the band's to make level still, Castle.Colony.Set_Pile_Labour: a stockpile's Built is
            --  False for nothing else)
            if not V.Yard and then not V.Built then
               Add (S, "Ground", "being made level by the band: a place opens as its ground is made", Shade => Dim);
            end if;
            if not V.Yard and then Stores_Moved then
               Add (S, "Closed", "the stores are in the stockyard: what lies here is carried over", Shade => Dim);
            end if;
            if V.Yard and then Storehouse = 0 then
               Add (S, "Storehouse", "not begun: asked for on the second morning", Shade => Dim);
            end if;
            --  (a farmstead's granary)
            if Granary_Of (Z) > 0 then
               declare
                  G  : constant Granary_View := Granary_At (Z);
                  Hv : constant House_View := House_At (G.House);
                  function Laid return String is (Percent (Float (Hv.Placed) / Float (Integer'Max (1, Hv.Blocks))));
               begin
                  Add (S, "Granary",
                       (case G.Stage is
                           when Not_Ordered => "",
                           when Clearing    => (if G.Stuck then "ordered: no room elsewhere for what lies on its ground"
                                                elsif Hv.Waits = For_A_Builder then "ordered: it waits for a builder"
                                                else "ordered: its ground is being cleared"),
                           when Raising     => "being built, " & Laid
                                               & (case Hv.Waits is
                                                     when Not_Waiting => "", when For_A_Builder => "; no builder",
                                                     when For_Wood => "; waits for wood", when For_Straw => "; waits for straw",
                                                     when For_Stone => "; waits for stone", when For_A_Way => "; no way to it"),
                           when In_Use      => "standing, " & Img (G.Taken) & " of its " & Img (G.Places) & " places in use",
                           when Emptying    => (if G.Stuck then "to come down: no room elsewhere for what it holds"
                                                else "to come down: it is being emptied"),
                           when Coming_Down => "being taken down, " & Laid & " left"),
                       Shade => (if G.Stuck or else Hv.Waits /= Not_Waiting then Bad else Plain));
               end;
            end if;
            --  (its own storehouse: the one in use, a replacement's, or one of a stockyard ordered removed)
            if V.Yard and then Store_Of (Z) > 0 then
               declare
                  Hv : constant House_View := House_At (Store_Of (Z));
               begin
                  Add (S, "Storehouse",
                       (if Hv.Marked then "being taken down"
                        elsif Hv.Phase = Standing then "standing"
                        else "being built, " & Percent (Float (Hv.Placed) / Float (Integer'Max (1, Hv.Blocks)))));
                  if Hv.Phase = Standing then
                     List_Furniture (S, Store_Of (Z));
                  end if;
               end;
            end if;
            --  (a lumber yard's campfire: John, 2026-12-09)
            if not V.Yard and then Yard_Fire (Z).Set then
               declare
                  F : constant Yard_Fire_View := Yard_Fire (Z);
               begin
                  Add (S, "Campfire",
                       (if not F.Built and then V.Purpose /= Lumber_Yard
                        then "begun and left (a lumber yard no more): " & Img (F.Stones) & " of " & Img (F.Stones_Of) & " "
                             & Castle.Actions.Thing_Word (Stone) & ", " & Img (F.Logs) & " of " & Img (F.Logs_Of) & " "
                             & Castle.Actions.Thing_Word (Wood)
                        elsif not F.Built
                        then "to be built: " & Img (F.Stones) & " of " & Img (F.Stones_Of) & " "
                             & Castle.Actions.Thing_Word (Stone) & ", " & Img (F.Logs) & " of " & Img (F.Logs_Of) & " "
                             & Castle.Actions.Thing_Word (Wood)
                        elsif F.Burning then "burning, " & Img (F.Fuel_H, 1) & " h of wood on it"
                        elsif F.Dying then "dying down, " & Img (F.Ember_H, 1) & " h left to restoke it"
                        else "out"),
                       Shade => (if F.Built and then F.Burning then Plain else Dim));
                  if F.Built then
                     Add (S, "Cooked food", Img (F.Stew) & " stew points at the fire");
                  end if;
               end;
            end if;
            if V.Yard and then V.Leaving then
               Add (S, "To go", "its stores are carried to the stockyard in use, then it is taken down", Shade => Dim);
            elsif V.Yard and then Z = Spare_Stockyard then
               Add (S, "Replacement", "shut until the stockyard in use is ordered removed", Shade => Dim);
            end if;
            --  what it holds: the stores' staples always, none or not (John, 2026-11-17: "Add stone,
            --  berries, apples, and salt to the list of resources in the stockpile/storeyard tooltip":
            --  a kind was listed only while some of it lay there); anything else while it holds some
            for K in Item_Kind loop
               if K in Sowing_Seed and then V.Purpose = Farmstead and then not V.Leaving and then Node_Stores then
                  null;  --  grouped under For sowing above
               elsif V.Holds (K) > 0 then
                  Add (S, Castle.Actions.Thing_Shown (K), Img (V.Holds (K)));
               elsif K in Berries | Wood | Stone | Straw | Meat | Hide | Vegetables | Apples | Salt
                 and then (not Node_Stores or else V.Purpose = No_Purpose or else Castle.Goods.Accepts (V.Purpose, K))
               then
                  Add (S, Castle.Actions.Thing_Shown (K), "none", Shade => Dim);
               end if;
            end loop;
            if Demand_Chain then               --  demand lands on the stores: what they are short of
               Add (S, "The stores ask for", Asked_List, Shade => (if Asked_List = "nothing" then Dim else Plain));
            end if;
         when Camp_Zone =>
            declare
               C : constant Camp_View := Camp_State;
            begin
               S.Title := To_Line ("The camp");
               S.Note := To_Line (Size);
               if not C.Built then                --  marked, and being built by the band
                  Add (S, "Hearth", "to be built", Shade => Dim);
                  Add (S, "Ground", (if C.Ground_Left = 0 then "ready"
                                     else Img (C.Ground_Left) & " square metres to make ready"),
                       Shade => (if C.Ground_Left = 0 then Plain else Dim));
                  if C.To_Dig + C.To_Fill > 0 then   --  its floor, to be made level
                     Add (S, "Floor",
                          (if C.To_Dig > 0 then Img (C.To_Dig) & " blocks of earth to dig off" else "")
                          & (if C.To_Dig > 0 and then C.To_Fill > 0 then ", " else "")
                          & (if C.To_Fill > 0 then Img (C.To_Fill) & " to fill" else ""),
                          Shade => Dim);
                  elsif C.Floor_Z >= 0.0 then
                     Add (S, "Floor", "level");
                  end if;
                  Add (S, "Stone", Img (C.Stones) & " of " & Img (Integer'(Hearth_Stones)));
                  Add (S, "Wood", Img (C.Frame) & " of " & Img (Integer'(Hearth_Wood)));
               else
                  Add (S, "Fire", (if C.Burning then "burning, " & Img (C.Fuel_H, 1) & " h of wood on it"
                                   elsif C.Dying then "dying down, " & Img (C.Ember_H, 1) & " h left to restoke it"
                                   else "out"),
                       Shade => (if C.Burning then Plain else Dim));
                  Add (S, "Firewood", (if C.Logs = 0 then "none stacked" else Load_Text (Wood, C.Logs) & " stacked"),
                       Shade => (if C.Logs = 0 then Dim else Plain));
                  Add (S, "Pot",
                       (if C.Stew = 0 and then C.In_Pot = 0 then "empty" else Img (C.Stew) & " of stew")
                       & (if C.Stirring then ", cooking" elsif C.In_Pot > 0 then ", " & Img (C.In_Pot) & " in, not cooked"
                          else ""),
                       Shade => (if C.Stew = 0 then Dim else Plain));
                  --  what the cook keeps in the stores for the next pot (nobody eats it raw)
                  if Cook_Holds then
                     declare
                        function Kept (At_K : Positive) return String is
                           Rest : constant String := (if At_K = Greens_Order'Last then "" else Kept (At_K + 1));
                           K    : constant Item_Kind := Greens_Order (At_K);
                        begin
                           if Cook_Held (K) = 0 then
                              return Rest;
                           end if;
                           return Img (Cook_Held (K)) & " " & Castle.Actions.Thing_Word (K)
                                  & (if Rest = "" then "" else ", " & Rest);
                        end Kept;
                     begin
                        if Kept (Greens_Order'First) /= "" then
                           Add (S, "Kept for the pot", Kept (Greens_Order'First));
                        end if;
                     end;
                  end if;
               end if;
               Add (S, "Seats", Img (C.Seats) & " of " & Img (Integer'(Seat_Logs)) & " laid");
               Town_Housing (S);
               --  (the places in its corners, and what lies on them: Castle.Colony.Set_Corner_Store)
               if V.Cells > 0 then
                  Add (S, "Places in its corners", Img (V.Cells) & ", " & Img (V.In_Use) & " in use");
               elsif (for some K in Item_Kind => V.Stored (K) > 0) then
                  Add (S, "Places in its corners", "closed: what lies there goes to the stockyard", Shade => Dim);
               end if;
               for K in Item_Kind loop
                  if V.Stored (K) > 0 then
                     Add (S, Castle.Actions.Thing_Shown (K), Img (V.Stored (K)));
                  end if;
               end loop;
               if Camp_Is_Square and then Walls_Left > 0 then     --  (the walls and stairs of its banks)
                  Add (S, "Walls", Img (Walls_Left) & " blocks of stone still to lay", Shade => Dim);
               end if;
               if not C.Built then                --  what its hearth still waits for
                  declare
                     function Short (K : Item_Kind) return String is
                        Rest : constant String := (if K = Item_Kind'Last then "" else Short (Item_Kind'Succ (K)));
                        Need : constant Integer := Build_Takes (Camp_Zone) (K) - V.Got (K);
                     begin
                        if Need <= 0 then
                           return Rest;
                        end if;
                        return Img (Need) & " " & Castle.Actions.Thing_Word (K) & (if Rest = "" then "" else ", " & Rest);
                     end Short;
                  begin
                     if Short (Item_Kind'First) /= "" then
                        Add (S, "Short of", Short (Item_Kind'First), Shade => Bad);
                     end if;
                     if C.Looking >= Float (Far_Reach_Max_M) then
                        Add (S, "Looked for it", "as far as " & Img (C.Looking, 0) & " m: no further is known",
                             Shade => Bad);
                     elsif C.Looking > 0.0 then
                        Add (S, "Looking for it", "as far as " & Img (C.Looking, 0) & " m from the stake");
                     end if;
                  end;
               end if;
               declare                         --  what the camp asks of the stores
                  Rows : constant Demand_List := Current_Demands;
                  function Asks (N : Positive) return String is
                  begin
                     if N > Rows'Last then
                        return "";
                     end if;
                     declare
                        R    : constant Demand_Row := Rows (N);
                        Rest : constant String := Asks (N + 1);
                     begin
                        if R.Who /= A_Zone or else R.Zone /= Z then
                           return Rest;
                        end if;
                        return Img (R.Amount) & " " & Name (R.What)
                          & (if R.Kind = By_The_Day then " a day" else " once") & (if Rest = "" then "" else ", " & Rest);
                     end;
                  end Asks;
               begin
                  if Asks (1) /= "" then
                     Add (S, "Asks for", Asks (1));
                  end if;
               end;
               if C.Set_Aside > 0 then
                  Add (S, "Promised", Img (C.Set_Aside) & " of the stew", Known => False);
               end if;
            end;
         when Habitation_Zone =>
            declare
               Unstaffed : Natural := 0;
            begin
               S.Title := To_Line (if Craft_Quarter (Z) then "Craft quarter" else "Housing");
               S.Note := To_Line (Size);
               if Craft_Quarter (Z) then
                  Add (S, "Carpenter's house",
                       (if Carpenter_House = 0 then "needs a housing lot"
                        elsif House_At (Carpenter_House).Zone /= Z then "in another quarter"
                        elsif House_At (Carpenter_House).Phase /= Standing then "being built"
                        elsif Has_Bench (Carpenter_House) then Shed_Progress (Carpenter_House)
                        else "waiting for a workbench"));
               end if;
               Add (S, "Hovels",
                    (if V.Homes = 0 then "none begun"
                     else Img (V.Homes_Built) & " standing"
                          & (if V.Homes > V.Homes_Built then ", " & Img (V.Homes - V.Homes_Built) & " unfinished"
                             else "")),
                    Shade => (if V.Homes = 0 then Dim else Plain));
               Add (S, "Room for",
                    (if V.Lots = 0 then "no more hovels" elsif V.Lots = 1 then "1 more hovel"
                     else Img (V.Lots) & " more hovels"),
                    Shade => (if V.Lots = 0 then Dim else Plain));
               Town_Housing (S);
               for H in 1 .. House_Count loop        --  those being built, each on a line
                  declare
                     Hv : constant House_View := House_At (H);
                  begin
                     if Hv.Zone = Z and then Hv.Phase /= Standing then
                        if Hv.Waits = For_A_Builder then
                           Unstaffed := Unstaffed + 1;
                        end if;
                        Add (S, Capital (House_Name (H)),
                             (if Hv.Marked then "being taken down: "
                              else "") &
                             (case Hv.Phase is
                                 when Ground => "the ground", when Flooring => "the floor",
                                 when Framing => "the frame",
                                 when Walling => "the walls", when Roofing => "the roof",
                                 when Trimming | Standing => "the roof's trimming", when Yard => "the yard")
                             & (if Hv.Blocks > 0 then ", " & Percent (Float (Hv.Placed) / Float (Hv.Blocks)) else "")
                             & (case Hv.Waits is
                                   when Not_Waiting => "", when For_A_Builder => "; no builder",
                                   when For_Wood => "; waits for wood", when For_Straw => "; waits for straw",
                                   when For_Stone => "; waits for stone",
                                   when For_A_Way => "; no way to it"),
                             Shade => (if Hv.Waits = Not_Waiting then Plain else Bad));
                     end if;
                  end;
               end loop;
               if Any (V.Short) then
                  Add (S, "Still takes", List (V.Short));
               end if;
               if Unstaffed > 0 then
                  Add (S, "Builders", "none assigned to " & Img (Unstaffed) & (if Unstaffed = 1 then " site" else " sites"),
                       Shade => Bad);
               end if;
            end;
         when Fisher_Zone =>
            S.Title := To_Line ("Fisher's hut");
            S.Note := To_Line (Size);
            declare
               H : constant Natural := Fisheries.Hut_At (Z);
            begin
               Add (S, "Lake shore", (if H = 0 then "Site reserved"
                                      elsif House_At (H).Marked then "Being taken down"
                                      elsif House_At (H).Phase = Standing then "Hut built" else "Under construction"));
            end;
         when Stable_Zone =>
            declare
               Horses_In, Carts_In : Natural := 0;
               F : constant Manger_View := Manger_At (Z);
            begin
               S.Title := To_Line ("Stable");
               S.Note := To_Line (Size);
               if Stable_Capacity (Z) > 0 then
                  Add (S, "Stalls",
                       (if V.Built then Img (Stable_Capacity (Z)) & " ready"
                        elsif Open_Stalls (Z) > 0 then Img (Open_Stalls (Z)) & " open of " & Img (Stable_Capacity (Z))
                        else Img (Stable_Capacity (Z)) & " planned"));
                  if Open_Stalls (Z) > 0 then
                     declare
                        Beds : constant Shelter_View := Stable_Shelter (Z);
                        Heap : constant Compost_View := Compost_At (Z);
                        Dirty, Worn, Inbound : Natural := 0;
                        Loose : Natural := Boolean'Pos (Heap.Dropped);
                     begin
                        for Bay in 1 .. Open_Stalls (Z) loop
                           if Beds.Dirty (Bay) then
                              Dirty := Dirty + 1;
                           end if;
                           if Beds.Wear (Bay) = Litter_Nights then
                              Worn := Worn + 1;
                           end if;
                        end loop;
                        for L of Heap.Sweepings loop
                           Loose := Loose + Boolean'Pos (L.Day > 0);
                        end loop;
                        for I in 1 .. Members loop
                           declare
                              Trip : constant Cleanout_View := Cleanout_At (I);
                           begin
                              if Trip.Yard = Z and then Trip.Loaded then
                                 Inbound := Inbound + 1;
                              end if;
                           end;
                        end loop;
                        if Heap.Fresh + Heap.Ripe + Inbound + Loose > 0 then
                           Add (S, "Manure", Img (Heap.Ripe) & " ready, " & Img (Heap.Fresh) & " fresh"
                                & (if Inbound > 0 then ", " & Img (Inbound) & " incoming" else "")
                                & (if Loose > 0 then ", " & Img (Loose) & " to recover" else ""));
                        end if;
                        if Dirty + Worn > 0 then
                           Add (S, "Bedding",
                                (if Dirty > 0 then Img (Dirty) & " to clean after turnout" else "clean")
                                & (if Worn = 0 then "" else ", " & Img (Worn) & " need fresh straw"));
                        end if;
                     end;
                  end if;
                  if V.Built and then not V.Leaving and then Stable_Wanted then
                     declare
                        --  A fixed first shed still points at the modular second.
                        Target : constant Natural := (if Stable_Extension_Site (Z) = Z then Z else Stable_Extension_Site);
                     begin
                        if Spare_Stable = 0 and then Horse_Count > Stable_Capacity (Z) then
                           Add (S, "Room", (if Target = Z then "Use Stable to check space here or try a second site"
                                            else "Use Stable to check a second site"));
                        elsif Target = Z then
                           Add (S, "Room", "Use Stable here to check space for more stalls");
                        elsif Target /= 0 then
                           Add (S, "Room", "Use Stable on the second yard (zone " & Img (Target) & ") to check space");
                        end if;
                     end;
                  end if;
               end if;
               for K in 1 .. Horse_Count loop
                  if Horse (K).Here and then Zone_On (Horse (K).At_P.X, Horse (K).At_P.Y) = Z then
                     Horses_In := Horses_In + 1;
                  end if;
               end loop;
               for K in 1 .. Cart_Count loop
                  if Cart_Of (K).Here and then not Cart_Of (K).Towed
                    and then Zone_On (Cart_Of (K).At_P.X, Cart_Of (K).At_P.Y) = Z
                  then
                     Carts_In := Carts_In + 1;
                  end if;
               end loop;
               declare
                  P : constant Pen_View := Pen_At (Z);
               begin
                  Add (S, "Building",
                       (if V.Built and then P.Laid = 0 then "none built"
                        elsif V.Built and then P.Wall_Blocks > P.Wall_Laid
                        then "standing, its pen fenced; its banks being walled: " & Img (P.Wall_Laid) & " of "
                             & Img (P.Wall_Blocks) & " blocks, " & Img (P.Stones_Got) & " of " & Img (P.Stones) & " stones brought"
                        elsif V.Built then "standing, its pen fenced"
                        elsif P.Beds_Left > 0 then "bedding stalls, " & Img (P.Beds_Left)
                          & (if P.Beds_Left = 1 then " sheaf needed" else " sheaves needed")
                        elsif P.To_Remove > 0 then "new pen closed, removing the old end and cross fence"
                        elsif P.Ground_Left > 0 then "grading the yard and pasture"
                        else "being built: " & Img (P.Laid) & " of " & Img (P.Blocks) & " blocks; "
                             & Img (P.Logs_Got) & " of " & Img (P.Logs) & " logs, " & Img (P.Sheaves_Got) & " of "
                             & Img (P.Sheaves) & " sheaves brought"),
                       Shade => (if V.Built then Plain else Dim));
               end;
               if F.Here and then (Z = Stable or else F.Staged + F.Sheaves > 0
                                   or else (for some K in 1 .. Horse_Count => Stall_Home (K) = Z))
               then
                  if Z = Leaving_Stable then
                     Add (S, "Removal", "Waiting for feed space. Free or add a mixed stockpile.", Shade => Bad);
                  end if;
                  if F.Hay_Staged + F.Hay_In_Trough > 0 then
                     Add (S, "Hay", Img (F.Hay_Staged) & " ready, " & Img (F.Hay_In_Trough) & " in the trough");
                  end if;
                  Add (S, "Straw", Img (F.Staged - F.Hay_Staged) & " sheaves at its place, "
                       & Img (F.Sheaves - F.Hay_In_Trough) & " in the trough",
                       Shade => (if F.Sheaves = 0 then Bad else Plain));
               end if;
               Add (S, "Horses", (if Horses_In = 0 then "none in it" else Img (Horses_In) & " in it"),
                    Shade => (if Horses_In = 0 then Dim else Plain));
               Add (S, "Carts", (if Carts_In = 0 then "none in it" else Img (Carts_In) & " in it"),
                    Shade => (if Carts_In = 0 then Dim else Plain));
            end;
      end case;
      if Any (V.Coming) then
         Add (S, "Coming", List (V.Coming), Known => False);
      end if;
      if Any (V.Going) then
         Add (S, "Going", List (V.Going), Known => False);
      end if;
      if V.People > 0 then
         Add (S, "People here", Img (V.People));
      end if;
      return S;
   end Zone;

   ------------------------------------------------------------------ a house

   --  Count the material still laid out, independently of the
   --  delivery totals. Each split board supplies up to one bout.
   procedure List_Stacks (S : in out Sheet; H : Positive; V : House_View) is
      package P renames Castle.Piles;
      Back : constant Boolean := V.Lumber_Camp and then V.Phase in Framing | Walling | Roofing;
      Contents : Line;
      Timber, Thatch, Rock : Natural := 0;
      function Visible (Kind : P.Goods) return Natural is
         St : constant Site_Stack := Site_Stack_At (H, Kind);
      begin
         return (if St.Ready then St.Blocks else 0);
      end Visible;
      procedure Append (Text : String) is
      begin
         Contents := To_Line ((if Contents.N = 0 then "" else Str (Contents) & ", ") & Text);
      end Append;
      procedure Count (N : Natural; One : String; Many : String := "") is
      begin
         if N > 0 then
            Append (Img (N) & " " & (if N = 1 then One elsif Many = "" then One & "s" else Many));
         end if;
      end Count;
   begin
      if V.Kind = Castle.Buildings.Storehouse or else V.Marked or else V.Phase not in Ground .. Roofing then
         return;
      elsif Back then
         declare
            Site : constant Site_View := Site_Progress (H);
         begin
            Timber := Site.Spare_Wood;
            Thatch := Site.Spare_Straw;
         end;
      else
         Timber := Visible (P.Logs);
         Thatch := Visible (P.Sheaves);
         Rock := Visible (P.Stones);
      end if;
      Count (Timber / Planks_Per_Log, "log");
      Count ((Timber mod Planks_Per_Log + Lay_Blocks - 1) / Lay_Blocks, "board");
      Count ((Rock + Wall_Per_Stone - 1) / Wall_Per_Stone, "stone");
      if Back then
         Count (Thatch / Thatch_Per_Sheaf, "sheaf", "sheaves");
         if Thatch mod Thatch_Per_Sheaf > 0 then
            Append ("loose straw");
         end if;
      elsif Thatch > 0 then
         Count ((Thatch - 1) / (Thatch_Per_Sheaf * Carry_Limit (Straw)) + 1, "straw tie");
      end if;
      if Contents.N > 0 then
         Add (S, (if Back then "Back wall" elsif V.Kind = Castle.Buildings.Granary then "Before it" else "By the door"),
              Str (Contents));
      end if;
   end List_Stacks;

   function House (H : Positive) return Sheet is
      use type Castle.Equipment.Project;
      use type Castle.Equipment.Shed_Stage;
      V : constant House_View := House_At (H);
      Lake_Hut : constant Boolean := Is_Fisher_Lot (V.Zone);
      S : Sheet;
      Delivery : constant Table_View := Table_Delivery;
      function Progress return String is
        (case Delivery.Phase is
            when Packed => "awaiting pickup",
            when Collecting | Lifting_Table => "being collected",
            when Setting_Table => (if Delivery.Kind = EQ.Make_Shelves then "being fitted" else "being set up"),
            when others => "on its way");
      procedure List_Shelf (Second : Boolean; I : Natural) is
         function Contents return String is
            First : EQ.Tool := EQ.Axe;
            Any : Boolean := False;
         begin
            if not Has_Shelf (H, Second) then
               if Delivery.Home = H and then Delivery.Kind = EQ.Make_Shelves and then Delivery.Second = Second
               then
                  return Progress;
               end if;
               return (if Carpenter_House = 0 then "needs a craft quarter" else "requested");
            end if;
            if I > 0 then
               for T in EQ.Tool loop
                  if Shelved_Kit (I) (T) then
                     if Any then
                        return EQ.Name (First) & " and " & EQ.Name (T);
                     end if;
                     First := T;
                     Any := True;
                  end if;
               end loop;
            end if;
            return (if Any then EQ.Name (First) else "empty");
         end Contents;
      begin
         if Has_Shelf (H, Second) or else Wants_Shelf (H, Second) then
            Add (S, (if Second then "Second tool shelf" else "Tool shelf"), Contents);
         end if;
      end List_Shelf;
      function Order_Label return String is
        (EQ.Name (Bench_Order) & " (" & Img (Bench_Wood) & (if Bench_Wood = 1 then " log here)" else " logs here)"));
   begin
      S.Title := To_Line (Capital (House_Name (H)));
      if V.Kind = Castle.Buildings.Storehouse then
         S.Note := To_Line ((if V.Phase = Standing then "of timber, daub and thatch, its floor of plank, its yard fenced"
                             else "being built: the storehouse of the stockyard"));
         if V.Phase = Standing then
            List_Furniture (S, H);
         end if;
      elsif V.Kind = Castle.Buildings.Granary then
         declare
            G : constant Granary_View := Granary_At (V.Zone);
         begin
            S.Note := To_Line ((case G.Stage is
                                   when Clearing    => (if V.Waits = For_A_Builder then "ordered: it waits for a builder"
                                                        else "ordered: its ground is being cleared"),
                                   when Raising     => "a raised crib, being built",
                                   when Emptying    => "to come down: it is being emptied",
                                   when Coming_Down => "being taken down",
                                   when In_Use | Not_Ordered => "a raised crib of boards and thatch"));
            if G.Places > 0 and then G.Stage in In_Use | Emptying then
               Add (S, "Places", Img (G.Places) & ", " & Img (G.Taken) & " in use");
               for K in Item_Kind loop
                  if G.Holds (K) > 0 or else K in Grain | Seed_Grain | Vegetable_Seed then
                     Add (S, Castle.Actions.Thing_Shown (K), (if G.Holds (K) = 0 then "none" else Img (G.Holds (K))),
                          Shade => (if G.Holds (K) = 0 then Dim else Plain));
                  end if;
               end loop;
            end if;
            if G.Stuck then
               Add (S, "Waits for", "room elsewhere for what lies there", Shade => Bad);
            end if;
         end;
      elsif Lake_Hut then
         S.Title := To_Line ("Fisher's hut");
         S.Note := To_Line ((if V.Marked then "Being taken down"
                             elsif V.Phase = Standing then "Timber, daub and thatch by the lake"
                             else "Under construction by the lake"));
         if V.Phase = Standing and then not V.Marked then
            Add (S, "Smoking rack", (if Fisheries.On_Hooks (H) > 0 then Img (Fisheries.On_Hooks (H)) & " of 5 fish on hooks"
                                     elsif Fisheries.Has_Rack (H) then "Fitted, five empty hooks"
                                     elsif Delivery.Kind = EQ.Make_Smoking_Rack and then Delivery.Home = H then Progress
                                     elsif Carpenter_House = 0 or else House_At (Carpenter_House).Phase /= Standing then "Needs a carpenter's workshop"
                                     else "Ordered from the carpenter"));
            if Fisheries.Has_Rack (H) then
               if Fishing.Frozen (Fisheries.Site_At (V.Zone).Stand.Target) then
                  Add (S, "Shore", "Frozen until the thaw");
               end if;
               if Fisheries.Collector (H) > 0 then
                  Add (S, "Collecting", Name_Of (Fisheries.Collector (H)));
               end if;
               Add (S, "Fisher", (if Fisheries.Paused (H) then "Work paused"
                                   elsif Fisheries.Worker (H) > 0 then Name_Of (Fisheries.Worker (H))
                                   else "Waiting for a hunter"));
               Add (S, "Lives here", (if V.Owner = 0 then "Nobody" else Name_Of (V.Owner)));
               Add (S, "Pallet", (if V.Has_Bed then "Laid"
                                  elsif V.Owner = 0 then "No resident" else "Waiting for straw"));
            end if;
         end if;
      else
         S.Note := To_Line ((if V.Marked then "a hovel, being taken down"
                             elsif V.Phase = Standing then "a hovel of timber, daub and thatch" else "a hovel, being built"));
         Add (S, (if V.Phase = Standing then "Lives here" else "For"),
              (if V.Marked then "nobody: it is to be razed"
               elsif V.Owner in 1 .. Members then Name_Of (V.Owner)
               elsif Has_Residents (H) then "see remaining residents"
               elsif V.Phase = Standing then "nobody" else "whoever draws it when it stands"),
              Shade => (if V.Owner = 0 then Dim else Plain));
         if V.Phase = Standing and then not V.Marked and then Household_Start then
            declare
               Left : constant Float := Hearth_Hours (H);
               Hand : constant Natural := Hearth_Hand (H);
            begin
               Add (S, "Hearth", (if Left > 0.0 then (if Left > 2.0 then "Warming, " else "Embers, ") & Img (Left, 1) & " h left"
                                 elsif Hand /= 0 then "Firewood from " & Name_Of (Hand)
                                 else "Covered, unlit"), Shade => (if Left = 0.0 and Hand = 0 then Dim else Plain));
            end;
         end if;
         if Has_Table (H) or else Wants_Table (H) then
            Add (S, "Trestle table",
                 (if Has_Table (H) then "fitted"
                  elsif Delivery.Home = H and then Delivery.Kind = EQ.Make_Table then Progress
                  elsif Carpenter_House = 0 then "needs a craft quarter" else "requested"));
         end if;
         if Has_Stool (H) or else Wants_Stool (H) then
            declare
               I : constant Natural := Diner (H);
            begin
               Add (S, "Stool",
                    (if I > 0 then Name_Of (I) & (if Home_Meal (I) = At_Table then " eating" else " bringing stew")
                     elsif Has_Stool (H) then "under the table"
                     elsif Delivery.Home = H and then Delivery.Kind = EQ.Make_Stool then Progress
                     elsif Carpenter_House = 0 then "needs a craft quarter" else "requested"));
            end;
         end if;
         List_Shelf (False, V.Owner);
         if H = Carpenter_House then
            S.Title := To_Line ("Carpenter's house");
            S.Note := To_Line ((if Room_Of (H) = EQ.Enclosed then "Workroom and shuttered trestle"
                                elsif Shed_Of (H) = Castle.Equipment.Covered then "Timber shop with thatched shed"
                                else "Workshop croft of timber and thatch"));
            Add (S, "Carpenter", (if Carpenter = 0 then "vacant" else Name_Of (Carpenter)));
         end if;
         if H = Carpenter_House or else Has_Bench (H) then
            declare
               Trip : constant Timber_View := Workshop_Delivery;
               Bill : constant Timber_Request := Workshop_Request;
            begin
               if Bill.House = H then
                  List_Timber (S, Bill, Local => True);
                  if Bill.Short > 0 then
                     List_Logging (S, Demand_For (Wood));
                  end if;
               end if;
               if Trip.House = H then
                  Add (S, "Timber", Name_Of (Trip.Hand)
                       & (case Trip.Phase is
                             when Collecting_Log | Lifting_Log => " collecting a log",
                             when Staging_Log => " setting down a log",
                             when others => " bringing a log"));
               end if;
            end;
            Add (S, "Workbench",
                 (if H /= Bench_Site then (if Has_Bench (H) then "idle" else "planned")
                  elsif At_Shed or else Bench_Order in EQ.Enclosure | EQ.Stock_Rack | EQ.Store_Work then "ready"
                  elsif Bench_Order /= Castle.Equipment.No_Project then Order_Label
                  elsif Bench_Wood > 0 then "returning spare timber" else "ready"));
            if Has_Bench (H) and then (H = Carpenter_House or else Shed_Of (H) /= Castle.Equipment.Bare) then
               Add (S, "Work shed",
                    (if Table_Delivery.Source = H then
                       EQ.Name (Table_Delivery.Kind) & " awaiting collection"
                     elsif H = Bench_Site and then At_Shed and then Bench_Order /= EQ.Hang_Shutters
                          and then Shed_Of (H) = Castle.Equipment.Covered then
                        (if Bench_Wood > 0 and then Bench_Order = Castle.Equipment.No_Project then "returning spare timber"
                         else Order_Label)
                     elsif Room_Of (H) /= EQ.Open_Shop and then Shed_Access (H) then
                        (if H = Carpenter_House then "covered trestle ready" else "covered trestle (idle)")
                     else Shed_Progress (H) & (if H = Carpenter_House then "" else " (idle)")));
               if Table_Wood (H) > 0 and then (H /= Bench_Site or else Bench_Order not in EQ.Furniture) then
                  Add (S, "Furniture", Img (Table_Wood (H)) & (if Table_Wood (H) = 1 then " log" else " logs") & " set aside");
               end if;
               if Room_Of (H) /= EQ.Open_Shop then
                  Add (S, "Workroom", Room_Progress (H));
               end if;
               if Store_Of (H).Wall /= WR.No_Space then
                  Add (S, "Timber store",
                       (case Store_Of (H).Stage is
                           when WR.Planned => "waiting for a spare log",
                           when WR.Frame_Log => "frame log on site",
                           when WR.Framed => "roof needs a sheaf",
                           when WR.Roof_Straw => "thatch on site",
                           when WR.Covered => "long logs " & Img (Store_Of (H).Logs) & " of " & Img (EQ.Rack_Count'Last)));
               end if;
            end if;
         end if;
         if V.Lumber_Camp then
            S.Title := To_Line ("Lumber camp hovel");
            S.Note := To_Line ((case V.Bay is
                                  when Castle.Buildings.No_Bay => "Timber and thatch",
                                  when others => "Timber and thatch, angled bay")
                               & (if Household_Start then ", one household" else ", room for two"));
         end if;
         if V.Bunkmate /= 0 or else (V.Lumber_Camp and then not Household_Start) then
            Add (S, "Second resident", (if V.Bunkmate = 0 then "vacant" else Name_Of (V.Bunkmate)));
            List_Shelf (True, V.Bunkmate);
         end if;
         declare
            --  The same made pallets as Show_Beds, even when the
            --  household no longer occupies every sleeping place.
            Spare : Natural := Boolean'Pos (V.Has_Bed and then V.Owner = 0)
              + Boolean'Pos (V.Has_Second_Bed and then V.Bunkmate = 0);
         begin
            for Bed of V.Middle_Beds loop
               if Bed.Resident > 0 then
                  Add (S, (if Role_Of (Bed.Resident) = Grown_Child then "Adult" else "Child"),
                       Name_Of (Bed.Resident) & (if Bed.Made then ", bed made" elsif Beds then ", bed unmade" else ""));
               elsif Bed.Made then
                  Spare := Spare + 1;
               end if;
            end loop;
            if Household_Start and then V.Phase = Standing and then not V.Marked and then Spare > 0 then
               Add (S, "Spare straw beds",
                    Img (Spare) & (if Has_Residents (H) then " reserved for this household" else " made"));
            end if;
         end;
         if V.Marked then
            Add (S, "Marked", "for razing", Shade => Dim);     --  (nobody's: it is being taken down)
         end if;
      end if;
      if V.Phase /= Standing and then not (V.Kind = Castle.Buildings.Granary and then Granary_At (V.Zone).Stage = Emptying) then
         Add (S, (if V.Marked then "Taken down to" else "Work"),
              (case V.Phase is
                  when Ground => "the ground", when Flooring => "the floor", when Framing => "the frame",
                  when Walling => "the walls", when Roofing => "the roof",
                                 when Trimming | Standing => "the roof's trimming",
                                 when Yard => (if V.Kind = Castle.Buildings.Granary or else Lake_Hut then "the thatch"
                                               else "the yard: its ground beaten, its fence and gateways, its coverings")),
              Bar => (if V.Blocks > 0 then Float (V.Placed) / Float (V.Blocks) else 0.0));
         Add (S, "Builder",
              (if V.Builder in 1 .. Members then Name_Of (V.Builder)
               else "none: builders come from the " & Castle.Actions.Jobs_Shown (Forester)),
              Shade => (if V.Builder = 0 then Bad else Plain));
         if V.Takes (Stone) > 0 then
            Add (S, "Stone", Img (V.Got (Stone)) & " of " & Img (V.Takes (Stone)) & " stones");
         end if;
         Add (S, "Wood", Img (V.Got (Wood)) & " of " & Img (V.Takes (Wood)) & " logs");
         Add (S, "Straw", Img (V.Got (Straw)) & " of " & Img (V.Takes (Straw)) & " sheaves");
         List_Stacks (S, H, V);
         if V.Waits /= Not_Waiting then
            Add (S, "Waits for",
                 (case V.Waits is
                     when For_A_Builder => "a builder", when For_Wood => "wood in the stores",
                     when For_Straw => "straw in the stores", when For_A_Way => "a way to it",
                     when For_Stone => "stone in the stores",
                     when Not_Waiting => ""),
                 Shade => Bad);
         end if;
      end if;
      if Ladder_At (H).Standing then          --  (a ladder against an eave: its roof being thatched, or left there)
         Add (S, "Ladder",
              (if V.Phase = Standing then "left against its " else "against its ")
              & (case Ladder_At (H).Side is when 1 => "front", when 2 => "back", when 3 => "left", when others => "right")
              & " eave",
              Shade => (if V.Phase = Standing then Dim else Plain));
      end if;
      return S;
   end House;

   ------------------------------------------------------------------ the demand table

   --  "the camp 4 a day, 4 once; you 20": who asks for a good, from its rows.
   function Askers (Rows : Demand_List; Food : Boolean; K : Item_Kind) return String is
      A_Day : constant Natural := Food_A_Day;
      function Amount (R : Demand_Row) return String is
        (if not R.Food then Img (R.Amount)
         else Img ((if A_Day > 0 then Float (R.Amount) / Float (A_Day) else 0.0), 1) & " days");
      function Who (R : Demand_Row) return String is
        (case R.Who is
            when The_People => "the band",
            when A_Zone     => (if R.Zone > 0 and then Zone_At (R.Zone).Kind = Camp_Zone then "the camp"
                                else "zone " & Img (R.Zone)),
            when The_Paths  => "the paths",
            when The_Workshop => "workshop",
            when The_Storehouse => "fittings",
            when An_Order   => "you");
      function From (N : Positive; Last_Who : String) return String is
      begin
         if N > Rows'Last then
            return "";
         end if;
         declare
            R : constant Demand_Row := Rows (N);
         begin
            if R.Food /= Food or else (not Food and then R.What /= K) then
               return From (N + 1, Last_Who);
            end if;
            declare
               W    : constant String := Who (R);
               Part : constant String :=
                 (case R.Kind is
                     when By_The_Day => (if R.Food then "by the day" else Amount (R) & " a day"),
                     when Once       => Amount (R) & " once",
                     when Surplus    => Amount (R));
            begin
               return (if Last_Who = "" then W & " " elsif W = Last_Who then ", " else "; " & W & " ")
                 & Part & From (N + 1, W);
            end;
         end;
      end From;
   begin
      return From (1, "");
   end Askers;

   function Asked_List return String is
      function From (K : Item_Kind) return String is
         Rest : constant String := (if K = Item_Kind'Last then "" else From (Item_Kind'Succ (K)));
      begin
         if Demand_For (K).High > 0 and then Demand_For (K).Asked then
            return Castle.Actions.Thing_Word (K) & (if Rest = "" then "" else ", " & Rest);
         end if;
         return Rest;
      end From;
      Kinds : constant String := From (Item_Kind'First);
      Food  : constant Boolean := Food_Demand.High > 0 and then Food_Demand.Asked;
   begin
      return (if Food then "food" & (if Kinds = "" then "" else ", " & Kinds)
              elsif Kinds = "" then "nothing" else Kinds);
   end Asked_List;

   function Demand return Sheet is
      S : Sheet;
      Rows : constant Demand_List := Current_Demands;
      F : constant Good_View := Food_Demand;
      function State (G : Good_View) return String is
        (if not G.Asked then "" elsif G.Makers = 0 then ", asked of nobody" else ", asked");
      function Shade_Of (G : Good_View) return Tone is
        (if not G.Asked then Plain elsif G.Makers = 0 then Bad else Good);
      function Days (Points : Natural) return String is
        (Img ((if F.A_Day > 0 then Float (Points) / Float (F.A_Day) else 0.0), 1));
   begin
      S.Title := To_Line ("The stores");
      S.Note := To_Line ((if Demand_Chain then "what they have of what is asked" else "the demand chain is off"));
      if F.High > 0 then
         Add (S, "Food", Days (F.Have) & " of " & Days (F.High) & " days" & State (F), Shade => Shade_Of (F));
         Add (S, "  asked by", Askers (Rows, True, Nothing), Shade => Dim);
      end if;
      for K in Item_Kind loop
         declare
            G : constant Good_View := Demand_For (K);
         begin
            if G.High > 0 then
               Add (S, Castle.Actions.Thing_Shown (K), Img (G.Have) & " of " & Img (G.High) & State (G), Shade => Shade_Of (G));
               Add (S, "  asked by", Askers (Rows, False, K), Shade => Dim);
               if K = Wood then
                  declare
                     Bill : constant Timber_Request := Workshop_Request;
                  begin
                     List_Timber (S, Bill);
                     if G.Asked or else Bill.Short > 0 then
                        List_Logging (S, G);
                     end if;
                  end;
               end if;
            elsif Stored (K) > 0 then
               Add (S, Castle.Actions.Thing_Shown (K), Img (Stored (K)) & ", not asked for", Shade => Dim);
            end if;
         end;
      end loop;
      if S.N = 0 then
         Add (S, "Asked for", "nothing", Shade => Dim);
      end if;
      return S;
   end Demand;

   ------------------------------------------------------------------ a deer

   function Fishing_Bank (Id : Positive) return Sheet is
      package B renames Castle.Fishing_Banks;
      use type B.Finding;
      S : Sheet;
      G : constant Castle.Fishing_Grounds.Ground := Fishing.Marked (Id);
   begin
      if G.Count = 0 then
         return S;
      end if;
      S.Title := To_Line ("Fishing bank");
      S.Note := To_Line ("Right-click to withdraw permission");
      for I in 1 .. G.Count loop
         declare
            Condition : constant B.Finding := Fishing.Confirm (Id, I);
         begin
            Add (S, "Place" & I'Image,
                 (if Condition /= B.Ready then B.Feedback (Condition)
                  elsif Fishing.Frozen (G.Rods (I).Target) then "Frozen until the thaw"
                  else "Water " & Img (G.Rods (I).Depth_M, 2) & " m deep"),
                 Shade => (if Condition = B.Ready then Plain else Bad));
         end;
      end loop;
      return S;
   end Fishing_Bank;

   function Deer (K : Positive) return Sheet is
      S : Sheet;
      V : constant Castle.Deer_Sight.Sighting := Castle.Deer_Sight.Read (K);
   begin
      if not V.Present then
         return S;
      end if;
      S.Title := To_Line (case V.Kind is
                             when Castle.Deer.Fawn => "Fawn", when Castle.Deer.Doe => "Doe",
                             when Castle.Deer.Young_Stag => "Young stag", when Castle.Deer.Stag => "Stag");
      S.Note := To_Line ("a deer");
      Add (S, "Herd", Img (V.Size) & " deer");
      if Has_Stake and then V.Size <= Spare_Last then
         Add (S, "Hunted", "left to breed with" & Natural'Image (V.Size) & " remaining", Shade => Dim);
      end if;
      Add (S, "Mood", (if V.Alarmed then "alarmed" else "calm"), Shade => (if V.Alarmed then Bad else Plain));
      Add (S, "Doing",
           (if V.Alarmed then "bolting"
            else (case V.Activity is
                     when Castle.Deer.Graze => "grazing", when Castle.Deer.Alert => "watching",
                     when Castle.Deer.Idle => "standing")));
      return S;
   end Deer;

   ------------------------------------------------------------------ what a sheet holds

   function Known_Only (S : Sheet) return Sheet is
      R : Sheet := (Title => S.Title, Note => S.Note, Lost => S.Lost, others => <>);
   begin
      for K in 1 .. S.N loop
         if S.Rows (K).Known then
            R.N := R.N + 1;
            R.Rows (R.N) := S.Rows (K);
         end if;
      end loop;
      return R;
   end Known_Only;

   function Row_Named (S : Sheet; Name : String) return Natural is
   begin
      for K in 1 .. S.N loop
         if Str (S.Rows (K).Name) = Name then
            return K;
         end if;
      end loop;
      return 0;
   end Row_Named;

   function Value_Of (S : Sheet; Name : String) return String is
      K : constant Natural := Row_Named (S, Name);
   begin
      return (if K = 0 then "" else Str (S.Rows (K).Value));
   end Value_Of;

end Castle.Views;
