with Ada.Characters.Handling;
with Ada.Numerics.Elementary_Functions;
with Castle.Arable;
with Castle.Fishing_Banks;
with Castle.Design;
with Castle.Job_Ladder;
with Castle.Rows;
with Castle.Text; use Castle.Text;

package body Castle.Actions is

   Band_N    : Positive := Castle.Colony.Arrivals;
   Band_Seed : Castle.Hash.U64 := 1;

   Families : Boolean := False;

   procedure Set_Arrivals (Band : Positive; Seed : Castle.Hash.U64; With_Households : Boolean := False) is
   begin
      Band_N := Band;
      Families := With_Households;
      Band_Seed := Seed;
   end Set_Arrivals;

   function Rank_Of (Who : Actor) return Rank is
     (if Who = The_Player then Leader elsif Who = No_One then Nobody else Serf);

   function Row_Of (A : Action) return Row is
     (case A is
         when Raise_Stake      => (To_Line ("raise the homestake"), The_Ground, Leader),
         when Lay_Path         => (To_Line ("lay a path"), The_Ground, Leader),
         when Zone_Stockpile   => (To_Line ("zone a stockpile"), The_Ground, Leader),
         when Zone_Camp        => (To_Line ("zone the camp"), The_Ground, Leader),
         when Give_Job         => (To_Line ("give a job"), A_Person, Leader),
         when Follow           => (To_Line ("follow"), A_Person, Leader),
         when Ask_For_Counsel  => (To_Line ("ask for counsel"), A_Person, Leader),
         when Set_Reserve      => (To_Line ("set a reserve"), A_Stockpile, Leader),
         when Set_Winter_Store => (To_Line ("set the winter store"), A_Stockpile, Leader),
         when Spare_Apples     => (To_Line ("spare the apple trees"), The_Colony, Leader),
         when Spare_Deer       => (To_Line ("spare the deer"), The_Colony, Leader),
         when Zone_Housing     => (To_Line ("zone housing"), The_Ground, Leader),
         when Fill_Housing     => (To_Line ("zone housing inside paths"), The_Ground, Leader),
         when Place_Stockpile  => (To_Line ("place the stockpile"), The_Ground, Leader),
         when Zone_Stockyard   => (To_Line ("zone the stockyard"), The_Ground, Leader),
         when Unzone_Housing   => (To_Line ("take housing out"), The_Ground, Leader),
         when Mark_Hovel       => (To_Line ("mark a hovel for razing"), The_Ground, Leader),
         when Make_Builder     => (To_Line ("set to building"), A_Person, Leader),
         when Pull_Housing     => (To_Line ("zone housing with its path"), The_Ground, Leader),
         when Place_Stockyard  => (To_Line ("place the stockyard"), The_Ground, Leader),
         when Make_Stockman    => (To_Line ("name the stockman"), A_Person, Leader),
         when Make_Carpenter   => (To_Line ("name the carpenter"), A_Person, Leader),
         when Remove_Stockpile => (To_Line ("remove a stockpile"), A_Stockpile, Leader),
         when Place_Stable     => (To_Line ("place the stable"), The_Ground, Leader),
         when Remove_Path      => (To_Line ("remove a path"), The_Ground, Leader),
         when Make_Stockhand   => (To_Line ("name a stockhand"), A_Person, Leader),
         when Lay_Road         => (To_Line ("lay a road"), The_Ground, Leader),
         when Stock_Furniture     => (To_Line ("keep spare furniture"), A_Stockpile, Leader),
         when Designate_Craft     => (To_Line ("designate a craft quarter"), The_Ground, Leader),
         when More_Strips        => (To_Line ("survey more farm strips"), A_Stockpile, Leader),
         when Set_Strip_Length   => (To_Line ("set farm strip length"), A_Stockpile, Leader),
         when Keep_Bees          => (To_Line ("keep bees at an orchard"), A_Stockpile, Leader),
         when Raise_Granary      => (To_Line ("raise a granary"), A_Stockpile, Leader),
         when Order_Fisher_Hut   => (To_Line ("order a fisher's hut"), The_Ground, Leader),
         when Staff_Lake_Hut     => (To_Line ("staff the lake hut"), The_Ground, Leader),
         when Mark_Fishing       => (To_Line ("mark a fishing bank"), The_Ground, Leader),
         when Designate_Stockpile => (To_Line ("designate a stockpile"), A_Stockpile, Leader));

   function Name (A : Action) return String is (Str (Row_Of (A).Name));

   function May (Who : Actor; A : Action) return Boolean is (Rank_Of (Who) >= Row_Of (A).Least);

   function Job_Name (J : Job_Kind) return String is
     (case J is
         when Unassigned => "no job", when Gatherer => "gatherer", when Forester => "forester",
         when Hunter => "hunter", when Porter => "porter", when Cook => "cook");

   --  (the spec, "Document_Names")
   function Job_Shown (J : Job_Kind) return String is
     (if J = Unassigned then "No job"
      elsif Document_Names and then Castle.Rows.Of_Job (J) in Castle.Design.Job_Id
      then Castle.Design.Plain (Castle.Rows.Of_Job (J))
      else Capital (Job_Name (J)));

   function Trade_Shown (T : Trade_Kind) return String is
     (if T = No_Trade then ""
      elsif Document_Names and then Castle.Rows.Of_Trade (T) in Castle.Design.Job_Id
      then Castle.Design.Plain (Castle.Rows.Of_Trade (T))
      else (case T is
               when Builder => "Builder", when As_Stockman => "Stockman", when As_Carpenter => "Carpenter",
               when As_Stockhand => "Stockhand", when As_Fisher => "Fisher", when No_Trade => ""));

   function Jobs_Shown (J : Job_Kind) return String is (Ada.Characters.Handling.To_Lower (Job_Shown (J)) & "s");

   function Pile_Shown (Purpose : Pile_Purpose) return String is
     (if Purpose = No_Purpose then "Stockpile" else Castle.Design.Node_Name (Castle.Rows.Of_Purpose (Purpose)));

   --  (a thing's name as a player reads it: its row's, where it has a row)
   function Thing_Shown (K : Item_Kind) return String is
     (if Document_Things and then K not in Cart_Provision and then Castle.Rows.Of_Item (K) in Castle.Design.Thing_Id
      then Castle.Design.Name (Castle.Rows.Of_Item (K))
      else Capital (Castle.Colony.Name (K)));
   function Thing_Word (K : Item_Kind) return String is
     (if Document_Things and then K not in Cart_Provision and then Castle.Rows.Of_Item (K) in Castle.Design.Thing_Id
      then Ada.Characters.Handling.To_Lower (Castle.Design.Name (Castle.Rows.Of_Item (K)))
      else Castle.Colony.Name (K));

   --  (the spec, "Document_Skills")
   function Skill_Shown (K : Skill_Kind) return String is
     (if Document_Skills then Castle.Design.Name (Castle.Rows.Of_Skill (K)) else Capital (Castle.Colony.Name (K)));

   function Skill_Word (K : Skill_Kind) return String is
     (if Document_Skills then Ada.Characters.Handling.To_Lower (Castle.Design.Name (Castle.Rows.Of_Skill (K)))
      else Castle.Colony.Name (K));

   --  (twenty times the share, rounded down: a quarter of mastery is level 5, the first of an apprentice's)
   function Level_Of (Share : Float) return Castle.Design.Skill_Level is
     (Castle.Design.Skill_Level
        (Integer'Max (0, Integer'Min (20, Integer (Float'Floor (20.0 * Share + 1.0E-4))))));

   function Level_Number (Share : Float) return String is
     (if Document_Skills then Img (Integer (Level_Of (Share))) else Img (Integer (100.0 * Share)));

   function Level_Shown (Share : Float) return String is
     (if Document_Skills then Level_Number (Share) else Level_Number (Share) & " %");

   function Rank_Shown (Share : Float) return String is
     (if Document_Skills then Castle.Design.Id (Castle.Design.Rank_Of (Level_Of (Share))) else "");

   function Strip_Limit_M (Allow_Long : Boolean) return Positive is
     ((if Allow_Long then Castle.Arable.Bay_Count'Last else Castle.Arable.Short_Bays) * Castle.Arable.Metres_Per_Bay);

   --  The kinds a reserve can be set of.
   --  (apples since 2026-11-18: John, "Add apple gathering to the list of foods")
   function Has_Reserve (K : Item_Kind) return Boolean is
     (K in Wood | Straw | Meat | Vegetables | Apples | Grain | Hive_Goods | Fish);

   ------------------------------------------------------------------ orders

   function Path_Begin (P : Vec3) return Vec3 is (if Path_Snap then Path_Line_Start (P) else P);
   function Path_Pulled (From, P : Vec3) return Line_Reach is
     (if not Path_Snap then (To => P, Asked => P, Stop => Not_Stopped)
      elsif not Path_Cut then (To => Path_Line_End (From, P), Asked => Path_Line_End (From, P), Stop => Not_Stopped)
      else Path_Line_Reach (From, Path_Line_End (From, P)));
   function Path_Reach (From, P : Vec3) return Vec3 is (Path_Pulled (From, P).To);
   function None_Of (From : Vec3; Pull : Line_Reach) return Boolean is
     (Pull.Stop /= Not_Stopped and then abs (Pull.To.X - From.X) < 0.01 and then abs (Pull.To.Y - From.Y) < 0.01);
   function Road_Begin (P : Vec3) return Vec3 is (if Path_Snap then Road_Line_Start (P) else P);
   function Road_Pulled (From, P : Vec3) return Line_Reach is
      To0 : constant Vec3 := (if Path_Snap then Path_Line_End (From, P) else P);
      A0, A1, B0, B1 : Vec3;
      Ok  : Boolean;
   begin
      Road_Lanes (From, To0, P, A0, A1, B0, B1, Ok);
      if not Path_Snap or else not Path_Cut or else not Ok then
         return (To => To0, Asked => To0, Stop => Not_Stopped);
      end if;
      declare
         Ra   : constant Line_Reach := Path_Line_Reach (A0, A1);
         Rb   : constant Line_Reach := Path_Line_Reach (B0, B1);
         La   : constant Float := Ada.Numerics.Elementary_Functions.Sqrt ((Ra.To.X - A0.X) ** 2 + (Ra.To.Y - A0.Y) ** 2);
         Lb   : constant Float := Ada.Numerics.Elementary_Functions.Sqrt ((Rb.To.X - B0.X) ** 2 + (Rb.To.Y - B0.Y) ** 2);
         Full : constant Float := Ada.Numerics.Elementary_Functions.Sqrt ((To0.X - From.X) ** 2 + (To0.Y - From.Y) ** 2);
         L    : constant Float := Float'Min (La, Lb);
      begin
         if Full < 0.01 or else L >= Full - 0.01 then
            return (To => To0, Asked => To0, Stop => Not_Stopped);
         end if;
         --  (as far as the lane that stops first goes: a whole number of blocks along the line's way)
         return (To => (Float'Rounding ((From.X + (To0.X - From.X) * L / Full) * 4.0) * 0.25,
                        Float'Rounding ((From.Y + (To0.Y - From.Y) * L / Full) * 4.0) * 0.25,
                        (if La <= Lb then Ra.To.Z else Rb.To.Z)),
                 Asked => To0, Stop => (if La <= Lb then Ra.Stop else Rb.Stop));
      end;
   end Road_Pulled;
   function Road_Said (From, To, Toward : Vec3) return String is
      A0, A1, B0, B1 : Vec3;
      Ok : Boolean;
   begin
      Road_Lanes (From, To, Toward, A0, A1, B0, B1, Ok);
      if not Ok then
         return Path_Said (From, To);
      end if;
      declare
         Sa : constant String := Path_Said (A0, A1);
         Sb : constant String := Path_Said (B0, B1);
      begin
         return (if Sa'Length >= Sb'Length then Sa else Sb);
      end;
   end Road_Said;
   function Path_Stopped_Said (Pull : Line_Reach) return String is
     (if Pull.Stop = Not_Stopped then ""
      elsif abs (Pull.To.X - Pull.Asked.X) < 0.01 and then abs (Pull.To.Y - Pull.Asked.Y) < 0.01 then ""
      else "the path stops here: " & Path_Stop_Words (Pull.Stop, None_Laid => False));

   function Path_Said (From, To : Vec3) return String is
      S : constant Line_Survey := Path_Line_Survey (From, To);
   begin
      return (if S.Unlaid = 0 then ""
              else Img (S.Unlaid) & " of " & Img (S.Metres) & " m will not be laid: " & Path_Stop_Said (S.Why));
   end Path_Said;

   procedure Perform (O : Order; R : out Result) is
   begin
      R := (others => <>);
      if not May (O.By, O.What) then
         R.Why := Not_Permitted;
         return;
      end if;
      case O.What is
         when Raise_Stake =>
            if Has_Stake then
               R.Why := Not_Now;
               return;
            end if;
            if O.As_Square then
               Place_Square (O.Stake_At, O.Stake_Way, Band_N, Band_Seed, With_Households => Families);
            else
               Place_Stake (O.Stake_At, Band_N, Band_Seed, With_Households => Families);
            end if;
            R.Done := Has_Stake;
         when Lay_Path =>
            if not Has_Stake then
               R.Why := Not_Now;
               return;
            end if;
            declare
               From : constant Vec3 := Path_Begin (O.From);
               Pull : constant Line_Reach := Path_Pulled (From, O.To);
            begin
               R.Reached := Pull.To;
               R.Stopped := Pull.Stop;
               if None_Of (From, Pull) then           --  (none of it can be laid: refused, and why)
                  Path_Not_Laid (Pull.Stop);
               else
                  Lay_Path_Through (From, Pull.To, R.Count);
               end if;
               R.Done := R.Count > 0;
            end;
         when Lay_Road =>
            if not Has_Stake then
               R.Why := Not_Now;
               return;
            end if;
            declare
               From : constant Vec3 := Road_Begin (O.From);
               Pull : constant Line_Reach := Road_Pulled (From, O.To);
            begin
               R.Reached := Pull.To;
               R.Stopped := Pull.Stop;
               if None_Of (From, Pull) then           --  (none of it can be laid: refused, and why)
                  Path_Not_Laid (Pull.Stop);
               else
                  Lay_Road (From, Pull.To, O.To, R.Count);
               end if;
               R.Done := R.Count > 0;
            end;
         when Zone_Stockpile =>
            if not Has_Stake then
               R.Why := Not_Now;
               return;
            end if;
            Zone_Stockpile (O.X0, O.Y0, O.X1, O.Y1, R.Count);
            R.Done := R.Count > 0;
         when Zone_Camp =>
            Zone_Camp (O.Fire_At, R.Done);       --  with no stake, or a camp already, it says so itself
         when Place_Stockpile =>
            if not Has_Stake then
               R.Why := Not_Now;
               return;
            end if;
            if Box_Place then
               Place_Box (Stockpile_Box, O.Pile_At, O.Pile_Way, R.Count);
            else
               Place_Stockpile (O.Pile_At.X, O.Pile_At.Y, R.Count);
            end if;
            R.Done := R.Count > 0;
         when Zone_Stockyard =>
            if not Has_Stake then
               R.Why := Not_Now;
               return;
            end if;
            Zone_Stockyard (O.X0, O.Y0, O.X1, O.Y1, R.Count);
            R.Done := R.Count > 0;
         when Place_Stockyard =>
            if not Has_Stake then
               R.Why := Not_Now;
               return;
            end if;
            Place_Box (Stockyard_Box, O.Pile_At, O.Pile_Way, R.Count);
            R.Done := R.Count > 0;
         when Place_Stable =>
            if not Has_Stake then
               R.Why := Not_Now;
               return;
            end if;
            Place_Box (Stable_Box, O.Pile_At, O.Pile_Way, R.Count);    --  (Count: its ground, in block columns)
            R.Done := R.Count > 0;
         when Give_Job =>
            if not Can_Work (O.Whom) then
               R.Why := No_Such_Target;
               return;
            end if;
            Set_Job (O.Whom, O.Job, By => O.By);
            R.Done := True;
         when Make_Builder =>
            if not Can_Work (O.Whom) then
               R.Why := No_Such_Target;
               return;
            end if;
            Set_Job (O.Whom, Castle.Job_Ladder.Trades (Builder).Base, By => O.By);
            Set_Builder (O.Whom, True);
            R.Done := True;
         when Make_Stockman =>
            if not Can_Work (O.Whom) then
               R.Why := No_Such_Target;
               return;
            end if;
            Name_Stockman (O.Whom, By => O.By);
            R.Done := True;
         when Make_Stockhand =>
            if not Can_Work (O.Whom) then
               R.Why := No_Such_Target;
               return;
            end if;
            Name_Stockhand (O.Whom, By => O.By);
            R.Done := True;
         when Make_Carpenter =>
            if not Can_Work (O.Whom) then
               R.Why := No_Such_Target;
               return;
            end if;
            Name_Carpenter (O.Whom, By => O.By);
            R.Done := True;
         when Ask_For_Counsel =>
            if not May_Ask_Counsel (O.Whom) then
               R.Why := No_Such_Target;
               return;
            end if;
            Request_Counsel (O.Whom);
            R.Done := True;
         when Follow =>
            if O.Whom > Members then
               R.Why := No_Such_Target;
               return;
            end if;
            R.Done := True;                      --  the interface's to carry out
         when Set_Reserve =>
            if not Has_Reserve (O.Kind) then
               R.Why := No_Such_Target;
               return;
            end if;
            if O.Kind = Wood then
               Set_Wood_Reserve (O.Amount);
            else
               Set_Reserve (O.Kind, O.Amount);
            end if;
            R.Done := True;
         when Set_Winter_Store =>
            Set_Winter_Store (O.Days);
            R.Done := True;
         when Stock_Furniture =>
            Set_Furniture_Reserve (O.On);
            R.Done := True;
         when Spare_Apples =>
            Set_Protect_Apples (O.On);
            R.Done := True;
         when Spare_Deer =>
            Set_Spare_Deer (O.On);
            R.Done := True;
         when Zone_Housing =>
            if not Has_Stake then
               R.Why := Not_Now;
               return;
            end if;
            Zone_Housing (O.X0, O.Y0, O.X1, O.Y1, R.Count);
            R.Done := Housing_Refusal = "";      --  (room for no hovel yet is not a refusal: it can be pulled further)
         when Fill_Housing =>
            if not Has_Stake then
               R.Why := Not_Now;
               return;
            end if;
            Zone_Housing_Inside (O.Inside.X, O.Inside.Y, R.Count);
            R.Done := Housing_Refusal = "";
         when Pull_Housing =>
            if not Has_Stake then
               R.Why := Not_Now;
               return;
            end if;
            Pull_Housing (Pull_Line (O.Begun, O.Pulled_To), O.Rows, R.Count);
            R.Done := Pull_Refusal = "";         --  (room for no hovel yet is not a refusal, as for housing zoned)
         when Unzone_Housing =>
            declare
               Marked : Natural;
            begin
               Unzone_Housing (O.X0, O.Y0, O.X1, O.Y1, R.Count, Marked);
               R.Done := R.Count > 0 or else Marked > 0 or else Unzone_Lived_In > 0;
               R.Marked := Marked;
            end;
         when Remove_Stockpile =>
            if O.Pile not in 1 .. Zone_Count then
               R.Why := No_Such_Target;
               return;
            end if;
            Castle.Colony.Remove_Stockpile (O.Pile, O.Remove);
            R.Done := Removal_Refusal = "";
            if not R.Done then
               R.Why := The_Ground_Refused;
               return;
            end if;
         when Remove_Path =>
            declare
               Stretches : Natural;
            begin
               Castle.Colony.Remove_Path (O.Path_At.X, O.Path_At.Y, Stretches, R.Count);
               R.Done := Stretches > 0;
            end;
         when Designate_Craft =>
            if O.District not in 1 .. Zone_Count or else Zone_At (O.District).Kind /= Habitation_Zone
              or else Zone_At (O.District).Blocks = 0
            then
               R.Why := No_Such_Target;
               return;
            end if;
            Set_Craft_Quarter (O.District, O.Crafts);
            R.Done := Craft_Quarter (O.District) = O.Crafts;
         when More_Strips =>
            --  A stale six-strip order must never become a request for nine.
            if not Pile_Purposes or else Farm_Groups (O.Farm) not in 1 .. Castle.Arable.Group_Count'Last - 1
              or else O.Survey_Limit /= (Farm_Groups (O.Farm) + 1) * Castle.Arable.Strips_Per_Group
            then
               R.Why := No_Such_Target;
               return;
            end if;
            Expand_Farm (O.Farm);
            R.Count := O.Survey_Limit;
            R.Done := True;
         when Set_Strip_Length =>
            --  Apply the displayed choice. Replaying a stale order
            --  must never toggle the preference back.
            if not Pile_Purposes or else Farm_Groups (O.Strip_Farm) = 0
              or else Long_Strips (O.Strip_Farm) = O.Allow_Long
            then
               R.Why := No_Such_Target;
               return;
            end if;
            Set_Long_Strips (O.Strip_Farm, O.Allow_Long);
            R.Done := True;
            R.Count := Strip_Limit_M (O.Allow_Long);
         when Keep_Bees =>
            if O.Grove not in 1 .. Zone_Count or else Zone_At (O.Grove).Purpose /= Orchard
              or else Zone_At (O.Grove).Leaving
            then
               R.Why := No_Such_Target;
               return;
            end if;
            Order_Apiary (O.Grove, O.Install);
            R.Done := Apiary_At (O.Grove).Ordered = O.Install;
         when Raise_Granary =>
            if O.Grain_Farm not in 1 .. Zone_Count or else (not O.Raise_It and then Granary_Of (O.Grain_Farm) = 0) then
               R.Why := No_Such_Target;
               return;
            end if;
            Order_Granary (O.Grain_Farm, O.Raise_It);
            R.Done := Granary_Refusal = "";
         when Staff_Lake_Hut =>
            if O.Lake_Lot not in 1 .. Zone_Count or else Zone_On (O.Lake_At.X, O.Lake_At.Y) /= O.Lake_Lot then
               R.Why := No_Such_Target;
               return;
            end if;
            Fisheries.Set_Paused (O.Lake_Lot, O.Pause_Lake, R.Done);
         when Order_Fisher_Hut =>
            if not Has_Stake then
               R.Why := Not_Now;
               return;
            elsif O.Cancel_Hut = 0 then
               Fisheries.Reserve (O.Hut_At.X, O.Hut_At.Y, O.Hut_Way, R.Marked);
               R.Done := R.Marked > 0;
            elsif Zone_On (O.Hut_At.X, O.Hut_At.Y) = O.Cancel_Hut then
               Fisheries.Withdraw (O.Cancel_Hut, R.Done);
               R.Marked := O.Cancel_Hut;
            else
               R.Why := No_Such_Target;
               return;
            end if;
         when Mark_Fishing =>
            if not Has_Stake then
               R.Why := Not_Now;
               return;
            elsif O.Cancel_Bank = 0 then
               Fishing.Permit (O.Bank_At.X, O.Bank_At.Y, R.Marked);
               R.Done := R.Marked > 0;
               if R.Done then
                  R.Count := Fishing.Marked (R.Marked).Count;
               end if;
            elsif O.Cancel_Bank in Fishing.Ground_Id and then
              Fishing.At_Bank (O.Bank_At.X, O.Bank_At.Y) = O.Cancel_Bank
            then
               Fishing.Withdraw (O.Cancel_Bank);
               R.Done := Fishing.Refusal = "";
               R.Marked := O.Cancel_Bank;
            else
               R.Why := No_Such_Target;
               return;
            end if;
         when Designate_Stockpile =>
            if O.Yard not in 1 .. Zone_Count then
               R.Why := No_Such_Target;
               return;
            end if;
            Castle.Colony.Designate_Stockpile (O.Yard, O.As_What);
            R.Done := Designation_Refusal = "";
         when Mark_Hovel =>
            if O.Hovel not in 1 .. House_Count then
               R.Why := No_Such_Target;
               return;
            end if;
            Mark_Hovel (O.Hovel, O.Marked);                   --  (a storehouse is never marked)
            R.Done := House_At (O.Hovel).Marked = O.Marked;
            if not R.Done then
               R.Why := No_Such_Target;
               return;
            end if;
      end case;
      if not R.Done then
         R.Why := The_Ground_Refused;
      end if;
   end Perform;

   function Why_Not (O : Order; R : Result) return String is
     (case R.Why is
         when None => "",
         when Not_Permitted => "not permitted to " & Name (O.What),
         when No_Such_Target =>
           (case O.What is
               when Give_Job | Follow | Make_Builder | Make_Stockman | Make_Carpenter | Make_Stockhand =>
                 "there is nobody there to " & Name (O.What),
               when Ask_For_Counsel => "The priest cannot give counsel just now.",
               when More_Strips =>
                 (if not Pile_Purposes or else Farm_Groups (O.Farm) = 0 then "Choose an active farmstead."
                  elsif Farm_Groups (O.Farm) = Castle.Arable.Group_Count'Last then "This farm already surveys up to nine strips."
                  else "The survey changed. Choose the new limit from the farmstead menu."),
               when Set_Strip_Length =>
                 (if not Pile_Purposes or else Farm_Groups (O.Strip_Farm) = 0 then "Choose an active farmstead."
                  else "This farm already limits new strips to " & Img (Strip_Limit_M (O.Allow_Long)) & " m."),
               when Set_Reserve       => "no reserve is kept of " & Thing_Word (O.Kind),
               when others            => "there is nothing there to do it to"),
         when Not_Now =>
           (if O.What = Raise_Stake then "the homestake is raised already" else "raise the homestake first"),
         when The_Ground_Refused =>
           (case O.What is
               when Raise_Stake    => (if O.As_Square then Square_Refusal else "there is no ground to raise it on"),
               when Lay_Path | Lay_Road => Path_Refusal,
               when Zone_Stockpile => Stockpile_Refusal,
               when Place_Stockpile => (if Box_Place then Box_Refusal else Stockpile_Refusal),
               when Zone_Stockyard => Stockyard_Refusal,
               when Place_Stockyard | Place_Stable => Box_Refusal,
               when Zone_Camp      => Camp_Refusal,
               when Zone_Housing | Fill_Housing => Housing_Refusal,
               when Pull_Housing   => Pull_Refusal,
               when Unzone_Housing => "there is no housing in it",
               when Remove_Stockpile => Removal_Refusal,
               when Order_Fisher_Hut => Fisheries.Refusal,
               when Staff_Lake_Hut => "the hut needs to be standing and fitted",
               when Mark_Fishing    => Fishing.Refusal,
               when Designate_Stockpile => Designation_Refusal,
               when Raise_Granary  => Granary_Refusal,
               when Remove_Path    => Path_Removal_Refusal,
               when others         => "it could not be done"));

   ------------------------------------------------------------------ what one may do to a thing

   function Menu_For (Who : Actor; T : Target) return Menu is
      M : Menu;

      --  A choice too many would be left out without a word: a build with checks on stops here instead.
      procedure Add (C : Choice) is
      begin
         pragma Assert (M.N < Max_Choices or else not May (Who, C.Todo.What), "more choices than a menu holds");
         if M.N < Max_Choices and then May (Who, C.Todo.What) then
            M.N := M.N + 1;
            M.Items (M.N) := C;
            M.Items (M.N).Todo.By := Who;
         end if;
      end Add;

      --  A step down and a step up of one number, as one line.
      procedure Add_Steps (Label : String; Down, Up : Order) is
      begin
         pragma Assert (M.N + 2 <= Max_Choices or else not May (Who, Down.What), "more choices than a menu holds");
         if M.N + 2 <= Max_Choices and then May (Who, Down.What) then
            Add ((Label => To_Line (Label), Todo => Down, Step => Fewer, others => <>));
            Add ((Label => To_Line (Label), Todo => Up, Step => More, others => <>));
         end if;
      end Add_Steps;

   begin
      case T.Kind is
         when The_Ground =>
            M.Title := To_Line ("The ground");
            if not Has_Stake then
               if Square_Stake then               --  (the square: held and turned by the interface)
                  Add ((Label => To_Line ("The homestake: a square of"
                                          & Integer'Image (Integer (Castle.Colony.Square_Side_New))
                                          & " m, its path round it"),
                        Todo => (What => Raise_Stake, By => Who, Stake_At => T.Point, As_Square => True,
                                 Stake_Way => 0),
                        Two_Point => True, others => <>));
               else
                  Add ((Label => To_Line ("Raise the homestake here"),
                        Todo => (What => Raise_Stake, By => Who, Stake_At => T.Point, As_Square => False,
                                 Stake_Way => 0), others => <>));
               end if;
            else
               declare
                  Z : constant Natural := Zone_On (T.Point.X, T.Point.Y);
               begin
                  if Z > 0 and then Zone_At (Z).Kind = Fisher_Zone then
                     --  This ground is already claimed. A path, another
                     --  lot or a stream permission could not begin here.
                     declare
                        H : constant Natural := Fisheries.Hut_At (Z);
                     begin
                        M.Title := To_Line ("Fisher's hut");
                        if H > 0 and then Fisheries.Has_Rack (H) and then House_At (H).Phase = Standing
                          and then not House_At (H).Marked
                        then
                           Add ((Label => To_Line ((if Fisheries.Paused (H) then "Reopen the fishing post"
                                                    else "Pause work at this hut")),
                                 Todo => (What => Staff_Lake_Hut, By => Who, Lake_Lot => Z,
                                          Lake_At => T.Point, Pause_Lake => not Fisheries.Paused (H)),
                                 others => <>));
                        end if;
                        if H = 0 then
                           Add ((Label => To_Line ("Cancel the fisher's hut"),
                                 Todo => (What => Order_Fisher_Hut, By => Who, Hut_At => T.Point,
                                          Hut_Way => 0, Cancel_Hut => Z), others => <>));
                        elsif House_At (H).Marked or else (not Has_Residents (H) and then not Fisheries.Has_Catch (H)) then
                           Add ((Label => To_Line ((if House_At (H).Marked then "Keep the fisher's hut"
                                                    else "Raze the fisher's hut")),
                                 Todo => (What => Mark_Hovel, By => Who, Hovel => H, Marked => not House_At (H).Marked),
                                 others => <>));
                        end if;
                        return M;
                     end;
                  elsif Z = 0 and then Fisheries.Nearby (T.Point.X, T.Point.Y) then
                     Add ((Label => To_Line ("Fisher's hut by the lake"),
                           Todo => (What => Order_Fisher_Hut, By => Who, Hut_At => T.Point,
                                    Hut_Way => 0, Cancel_Hut => 0),
                           Two_Point => True, others => <>));
                  end if;
               end;
               declare
                  package Banks renames Castle.Fishing_Banks;
                  Id : constant Natural := Fishing.At_Bank (T.Point.X, T.Point.Y);
                  B : constant Banks.Bank := (if Id = 0 then Fishing.Survey (T.Point.X, T.Point.Y)
                                              else (others => <>));
               begin
                  if Id > 0 or else B.Result not in Banks.Off_Map | Banks.Unknown | Banks.No_Water then
                     Add ((Label => To_Line
                             (if Id > 0 then "Withdraw fishing permission"
                              elsif B.Count = 2 then "Mark fishing bank for two"
                              elsif B.Count = 1 then "Mark fishing bank for one"
                              else "Check this fishing bank"),
                           Todo => (What => Mark_Fishing, By => Who, Bank_At => T.Point, Cancel_Bank => Id),
                           others => <>));
                  end if;
               end;
               Add ((Label => To_Line ("Path from here"),
                     Todo => (What => Lay_Path, By => Who, From => T.Point, To => T.Point),
                     Two_Point => True, others => <>));
               if Box_Place then                     --  (put down whole, with its path: the interface holds it)
                  Add ((Label => To_Line ("Stockpile, 10 by 10 m, with its path"),
                        Todo => (What => Place_Stockpile, By => Who, Pile_At => T.Point, Pile_Way => 0),
                        Two_Point => True, others => <>));
               elsif not One_Stockpile then
                  Add ((Label => To_Line ("Stockpile from here"),
                        Todo => (What => Zone_Stockpile, By => Who, X0 => T.Point.X, Y0 => T.Point.Y,
                                 X1 => T.Point.X, Y1 => T.Point.Y),
                        Two_Point => True, others => <>));
               elsif Stockpile_Count = 0 then        --  (the stockpile is placed once)
                  Add ((Label => To_Line ("Stockpile here, 10 by 10 m"),
                        Todo => (What => Place_Stockpile, By => Who, Pile_At => T.Point, Pile_Way => 0), others => <>));
               end if;
               if Stockyard_Wanted and then Yard_Box then   --  (put down whole, with its path: the interface holds it)
                  Add ((Label => To_Line ("Stockyard, 20 by 20 m, with its path"),
                        Todo => (What => Place_Stockyard, By => Who, Pile_At => T.Point, Pile_Way => 0),
                        Two_Point => True, others => <>));
               elsif Stockyard_Wanted then           --  (the stockyard is zoned once, and a replacement)
                  Add ((Label => To_Line ("Stockyard from here"),
                        Todo => (What => Zone_Stockyard, By => Who, X0 => T.Point.X, Y0 => T.Point.Y,
                                 X1 => T.Point.X, Y1 => T.Point.Y),
                        Two_Point => True, others => <>));
               end if;
               if Stable_Wanted then                 --  (put down whole, with its path; once, and a replacement)
                  Add ((Label => To_Line ("Stable with stalls, pasture and path"),
                        Todo => (What => Place_Stable, By => Who, Pile_At => T.Point, Pile_Way => 0),
                        Two_Point => True, others => <>));
               end if;
               if not Has_Camp then
                  Add ((Label => To_Line ("Camp here"),
                        Todo => (What => Zone_Camp, By => Who, Fire_At => T.Point), others => <>));
               end if;
               if Housing_Pull then                  --  (pulled with its path: the interface holds its beginning)
                  Add ((Label => To_Line ("Housing with its path, from here"),
                        Todo => (What => Pull_Housing, By => Who, Begun => T.Point, Pulled_To => T.Point,
                                 Rows => Side_Begun),
                        Two_Point => True, others => <>));
               else
                  Add ((Label => To_Line ("Housing from here"),
                        Todo => (What => Zone_Housing, By => Who, X0 => T.Point.X, Y0 => T.Point.Y,
                                 X1 => T.Point.X, Y1 => T.Point.Y),
                        Two_Point => True, others => <>));
               end if;
               if Path_Count > 0 then
                  Add ((Label => To_Line ("Housing inside these paths"),
                        Todo => (What => Fill_Housing, By => Who, Inside => T.Point), others => <>));
               end if;
               --  (on housing: ground out of it again, and a hovel's mark)
               if Zone_On (T.Point.X, T.Point.Y) > 0
                 and then Zone_At (Zone_On (T.Point.X, T.Point.Y)).Kind = Habitation_Zone
               then
                  declare
                     Z : constant Positive := Zone_On (T.Point.X, T.Point.Y);
                  begin
                     Add ((Label => To_Line (if Craft_Quarter (Z) then "Return this quarter to housing"
                                             else "Make this housing a craft quarter"),
                           Todo => (What => Designate_Craft, By => Who, District => Z, Crafts => not Craft_Quarter (Z)),
                           others => <>));
                  end;
                  Add ((Label => To_Line ("Take housing out from here"),
                        Todo => (What => Unzone_Housing, By => Who, X0 => T.Point.X, Y0 => T.Point.Y,
                                 X1 => T.Point.X, Y1 => T.Point.Y),
                        Two_Point => True, others => <>));
               end if;
               --  (only a hovel nobody owns: John, 2026-11-19, "limit razing buildings to unowned")
               if Hovel_At (T.Point.X, T.Point.Y) > 0
                 and then (House_At (Hovel_At (T.Point.X, T.Point.Y)).Marked
                           or else not Has_Residents (Hovel_At (T.Point.X, T.Point.Y)))
               then
                  declare
                     H : constant Positive := Hovel_At (T.Point.X, T.Point.Y);
                  begin
                     Add ((Label => To_Line ((if House_At (H).Marked then "Keep this hovel (lift the mark)"
                                              else "Raze this hovel (nobody's)")),
                           Todo => (What => Mark_Hovel, By => Who, Hovel => H, Marked => not House_At (H).Marked),
                           others => <>));
                  end;
               end if;
            end if;
         when A_Person =>
            if T.Index in 1 .. Members then
               M.Title := To_Line (Name_Of (T.Index));
               if Can_Work (T.Index) then
                  for J in Job_Kind loop
                     --  (the cook's is come to by skill, not given: a development entry, in its old row)
                     if J /= Cook or else Dev_Jobs then
                        Add ((Label => To_Line
                                (Job_Shown (J)
                                 & (if Skills and then Has_Skill (J)
                                    then ": " & Level_Shown (Skill_Of (T.Index, Job_Skill (J))) & ", x"
                                         & Img (Aptitude_Of (T.Index, Job_Skill (J)), 1)
                                    else "")),
                              Todo => (What => Give_Job, By => Who, Whom => T.Index, Job => J),
                              Is_Now => Job_Of (T.Index) = J and then not Is_Builder (T.Index)
                                        and then not (Dev_Jobs and then (Stockman_Named (T.Index)
                                                                         or else Stockhand_Named (T.Index)
                                                                         or else Carpenter_Named (T.Index))),
                              others => <>));
                     end if;
                  end loop;
                  if Dev_Jobs then              --  (the jobs a serf comes to by itself, for development)
                     declare
                        --  (its name, the skill it is taken up by and the job it stands on: the ladder's)
                        procedure Trade_Row (Trade : Trade_Kind; What : Action; Now : Boolean) is
                           Name  : constant String := Trade_Shown (Trade);
                           Skill : constant Skill_Kind := Castle.Job_Ladder.Trades (Trade).Skill;
                           Base  : constant Job_Kind := Castle.Job_Ladder.Trades (Trade).Base;
                        begin
                           Add ((Label => To_Line
                                   (Name
                                    & (if Skills
                                       then ": " & Level_Shown (Skill_Of (T.Index, Skill)) & ", x"
                                            & Img (Aptitude_Of (T.Index, Skill), 1)
                                       else "")),
                                 Todo => (case What is
                                             when Make_Stockman =>
                                               (What => Make_Stockman, By => Who, Whom => T.Index, Job => Base),
                                             when Make_Stockhand =>
                                               (What => Make_Stockhand, By => Who, Whom => T.Index, Job => Base),
                                             when Make_Carpenter =>
                                               (What => Make_Carpenter, By => Who, Whom => T.Index, Job => Base),
                                             when others =>
                                               (What => Make_Builder, By => Who, Whom => T.Index, Job => Base)),
                                 Is_Now => Now, others => <>));
                        end Trade_Row;
                     begin
                        Trade_Row (Builder, Make_Builder, Is_Builder (T.Index));
                        Trade_Row (As_Stockman, Make_Stockman, Stockman_Named (T.Index));
                        if Stockhands then           --  (worked in on 2026-11-28: his "keep adding new jobs as we work them in")
                           Trade_Row (As_Stockhand, Make_Stockhand, Stockhand_Named (T.Index));
                        end if;
                        Trade_Row (As_Carpenter, Make_Carpenter,
                                   Carpenter_Named (T.Index) and then not Is_Builder (T.Index));
                     end;
                  end if;
               end if;
               if May_Ask_Counsel (T.Index) then
                  Add ((Label => To_Line (Capital (Name (Ask_For_Counsel))),
                        Todo => (What => Ask_For_Counsel, By => Who, Whom => T.Index, Job => Unassigned), others => <>));
               end if;
               Add ((Label => To_Line ("Follow"),
                     Todo => (What => Follow, By => Who, Whom => T.Index, Job => Unassigned), others => <>));
            end if;
         when A_Stockpile =>
            M.Title := To_Line (Pile_Shown (if T.Index in 1 .. Zone_Count and then Zone_At (T.Index).Kind = Stockpile_Zone
                                            then Zone_At (T.Index).Purpose else No_Purpose));
            for K in Item_Kind loop
               if Has_Reserve (K) and then
                 (K not in Hive_Goods | Fish or else Reserve_Of (K) > 0 or else Have (K) > 0
                  or else (K = Fish and then
                    (Fisheries.Present or else Fishing.On_Hand > 0 or else
                       (for some Id in Fishing.Ground_Id => Fishing.Marked (Id).Count > 0)))
                  or else (K in Hive_Goods and then T.Index in 1 .. Zone_Count and then Zone_At (T.Index).Purpose = Orchard))
               then
                  declare
                     Now : constant Natural := (if K = Wood then Wood_Reserve else Reserve_Of (K));
                     Has : constant Natural := (if K = Wood then Wood_Total elsif K = Fish then Fishing.On_Hand else Have (K));
                     Increment : constant Positive := (if K in Hive_Goods then 1 elsif K = Fish then Carry_Limit (Fish) else Reserve_Step);
                  begin
                     Add_Steps
                       (Thing_Shown (K) & (if K = Grain then " for cooking" else "") & ": "
                        & (if Now = 0
                           then (if Demand_Chain then "none" elsif K = Wood then "no limit"
                                 elsif K = Vegetables then "any" else "none")
                           else Img (Has) & " of " & Img (Now)),
                        (What => Set_Reserve, By => Who, Kind => K, Amount => Integer'Max (0, Now - Increment)),
                        (What => Set_Reserve, By => Who, Kind => K, Amount => Now + Increment));
                  end;
               end if;
            end loop;
            Add_Steps
              ((if Winter_Store = 0 then "Winter store off"
                elsif Winter_Hold_Lifted then "Winter hold lifted (" & Img (Winter_Store) & "d)"
                else "Winter store " & Img (Store_Held_Days, 1) & " of " & Img (Winter_Store)
                  & (if Winter_Store = 1 then " day" else " days")),
               (What => Set_Winter_Store, By => Who, Days => (if Winter_Store = 0 then 0 else Winter_Store - 1)),
               (What => Set_Winter_Store, By => Who, Days => Winter_Store + 1));
            if T.Index = 0 or else T.Index = Stockyard then
               Add ((Label => To_Line ("Keep spare furniture"),
                     Todo => (What => Stock_Furniture, By => Who, On => not Furniture_Reserve),
                     Is_Now => Furniture_Reserve, others => <>));
            end if;
            --  (the stockpile itself, where the menu is one's: removed, or the order taken back; never the stockyard)
            --  (a stockyard, since 2026-12-08: ordered removed once its replacement stands, Set_Yard_Replace; the
            --  colony refuses it until then, and the order is not taken back)
            if T.Index in 1 .. Zone_Count and then Zone_At (T.Index).Kind = Stockpile_Zone and then Zone_At (T.Index).Yard
              and then Yard_Replace and then not Zone_At (T.Index).Leaving and then Zone_At (T.Index).Blocks > 0
            then
               Add ((Label => To_Line ("Remove this stockyard"),
                     Todo => (What => Remove_Stockpile, By => Who, Pile => T.Index, Remove => True),
                     others => <>));
            end if;
            if T.Index in 1 .. Zone_Count and then Zone_At (T.Index).Kind = Stockpile_Zone and then not Zone_At (T.Index).Yard
              and then Zone_At (T.Index).Blocks > 0
            then
               Add ((Label => To_Line (if Zone_At (T.Index).Leaving then "Keep this stockpile" else "Remove this stockpile"),
                     Todo => (What => Remove_Stockpile, By => Who, Pile => T.Index, Remove => not Zone_At (T.Index).Leaving),
                     others => <>));
            end if;
            --  (and designated for a purpose, or made one like any other again: a lumber yard, John, 2026-12-09;
            --  offered whether or not a forest stands by it: the colony says why not)
            if T.Index in 1 .. Zone_Count and then Zone_At (T.Index).Kind = Stockpile_Zone and then not Zone_At (T.Index).Yard
              and then Zone_At (T.Index).Blocks > 0
              and then (Zone_At (T.Index).Purpose /= No_Purpose
                        or else (Pile_Purposes and then not Zone_At (T.Index).Leaving))
            then
               declare
                  V : constant Zone_View := Zone_At (T.Index);
                  procedure Offer (Name : String; Purpose : Pile_Purpose) is
                  begin
                     Add ((Label => To_Line (Name),
                           Todo => (What => Designate_Stockpile, By => Who, Yard => T.Index, As_What => Purpose),
                           others => <>));
                  end Offer;
               begin
                  if Pile_Purposes and then Farm_Groups (T.Index) in 1 .. Castle.Arable.Group_Count'Last - 1 then
                     declare
                        Limit : constant Positive := (Farm_Groups (T.Index) + 1) * Castle.Arable.Strips_Per_Group;
                     begin
                        Add ((Label => To_Line ("Survey up to " & Img (Limit) & " strips"),
                              Todo => (What => More_Strips, By => Who, Farm => T.Index, Survey_Limit => Limit), others => <>));
                     end;
                  end if;
                  if Pile_Purposes and then Farm_Groups (T.Index) > 0 then
                     declare
                        Longer : constant Boolean := not Long_Strips (T.Index);
                        Label : constant String := (if Longer then "Allow strips up to " else "Limit new strips to ");
                     begin
                        Add ((Label => To_Line (Label & Img (Strip_Limit_M (Longer)) & " m"),
                              Todo => (What => Set_Strip_Length, By => Who, Strip_Farm => T.Index, Allow_Long => Longer),
                              others => <>));
                     end;
                  end if;
                  if not V.Leaving and then (Granary_Of (T.Index) > 0 or else (V.Purpose = Farmstead and then Granary_Rule)) then
                     declare
                        G : constant Granary_View := Granary_At (T.Index);
                        Raise_One : constant Boolean := G.Stage in Not_Ordered | Emptying | Coming_Down;
                     begin
                        Add ((Label => To_Line (if G.Stage = Not_Ordered then "Raise a granary here"
                                                elsif Raise_One then "Keep the granary"
                                                elsif G.Stage = In_Use then "Take the granary down"
                                                else "Give up the granary"),
                              Todo => (What => Raise_Granary, By => Who, Grain_Farm => T.Index, Raise_It => Raise_One),
                              others => <>));
                     end;
                  end if;
                  if V.Purpose = Orchard and then Node_Stores and then not V.Leaving then
                     declare
                        Order_Bench : constant Boolean := not Apiary_At (T.Index).Ordered;
                     begin
                        Add ((Label => To_Line (if Order_Bench then "Keep bees here" else "Remove the apiary"),
                              Todo => (What => Keep_Bees, By => Who, Grove => T.Index, Install => Order_Bench),
                              others => <>));
                     end;
                  end if;
                  if V.Purpose = Lumber_Yard then
                     Offer ("A lumber yard no more", No_Purpose);
                  elsif V.Purpose in Farmstead | Orchard | Hunting_Lodge then
                     Offer ("Restore mixed storage", No_Purpose);
                  end if;
                  if Pile_Purposes and then not V.Leaving then
                     if V.Purpose /= Lumber_Yard then
                        Offer ("Make this a lumber yard", Lumber_Yard);
                     end if;
                     if V.Purpose /= Farmstead then
                        Offer ("Make this a farmstead", Farmstead);
                     end if;
                     if V.Purpose /= Hunting_Lodge and then Lodge_Orders then
                        Offer ("Make this a hunting lodge", Hunting_Lodge);
                     end if;
                     if V.Purpose /= Orchard then
                        Offer ("Make this an orchard", Orchard);
                     end if;
                  end if;
               end;
            end if;
         when The_Camp =>
            M.Title := To_Line ("The camp");      --  nothing to do to it yet
         when A_Deer =>
            M.Title := To_Line ("A deer");        --  nor to a deer
         when The_Colony =>
            M.Title := To_Line ("The colony");
            Add ((Label => To_Line ("Spare apples"),
                  Todo => (What => Spare_Apples, By => Who, On => not Protect_Apples),
                  Is_Now => Protect_Apples, others => <>));
            Add ((Label => To_Line ("Spare deer"),
                  Todo => (What => Spare_Deer, By => Who, On => not Castle.Colony.Spare_Deer),
                  Is_Now => Castle.Colony.Spare_Deer, others => <>));
      end case;
      return M;
   end Menu_For;

end Castle.Actions;
