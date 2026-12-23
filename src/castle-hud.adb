with Castle.Views;
with Ada.Characters.Handling;
with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Castle.Fields;
with Castle.Geology;
with Castle.Text;   use Castle.Text;
with Castle.UI;     use Castle.UI;

package body Castle.HUD is

   use Castle.Maps;
   Degree : constant Character := Character'Val (176);

   function Pretty (M : Material) return String is
      S : String := Material'Image (M);
   begin
      for I in S'Range loop
         if S (I) = '_' then
            S (I) := ' ';
         elsif I > S'First then
            S (I) := Ada.Characters.Handling.To_Lower (S (I));
         end if;
      end loop;
      return S;
   end Pretty;

   function Compass (Dx, Dy : Float) return String is
      Names : constant array (0 .. 7) of String (1 .. 2) :=
        ["E ", "NE", "N ", "NW", "W ", "SW", "S ", "SE"];
   begin
      if abs Dx + abs Dy < 1.0E-6 then
         return "-";
      end if;
      declare
         A : constant Float := Arctan (Dy, Dx);                 --  -pi .. pi, 0 east
         K : constant Integer := Integer (Float'Floor (A / (Ada.Numerics.Pi / 4.0) + 0.5)) mod 8;
         N : constant String := Names (K);
      begin
         return (if N (2) = ' ' then N (1 .. 1) else N);
      end;
   end Compass;

   function Kind_Name (K : Deposit_Kind) return String is
     (case K is
         when Coal_Vein      => "Coal vein",
         when Iron_Vein      => "Iron vein",
         when Salt_Vein      => "Salt vein",
         when Bog_Iron_Patch => "Bog iron");

   function Metres (M : Float) return String is
     (if M < 10.0 then Img (M, 1) & " m" else Img (M, 0) & " m");

   ---------------------------------------------------------------- status

   procedure Status_Panel (S : Status; Tools : in out Tool_State; Weather_Bars : Boolean) is
      use Castle.Climate;
      D   : constant Float := Day_Of_Year (S.Clock);
      H   : constant Float := Hour_Of_Day (S.Clock);
      Hh  : constant Integer := Integer (Float'Floor (H));
      Mm  : constant Integer := Integer (Float'Floor ((H - Float (Hh)) * 60.0));
      Wx  : Weather renames S.Weather;
      T   : constant Float := Temperature_At (Wx, S.Focus_Z);
      Spd : constant Float := Sqrt (Wx.Wind_X ** 2 + Wx.Wind_Y ** 2);
      Sky : constant String :=
        (if Wx.Snow > 0.05 then (if Wx.Snow > 0.6 then "Heavy snow" else "Snow")
         elsif Wx.Rain > 0.05 then (if Wx.Rain > 0.6 then "Heavy rain" else "Rain")
         elsif Wx.Cloud_Cover > 0.7 then "Overcast"
         elsif Wx.Cloud_Cover > 0.35 then "Cloudy" else "Clear");
      function Two (V : Integer) return String is (if V < 10 then "0" & Img (V) else Img (V));
      P : Panel := Begin_Panel (6.0, 6.0, 150.0, Castle.Views.Calendar_Date (D));
   begin
      Value (P, "Time", Two (Hh) & ":" & Two (Mm));
      Value (P, "Sky", Sky);
      Value (P, "Temperature", Img (T, 0) & Degree & "C",
             (if T <= 0.0 then Bar_Blue else Ink));
      --  Wind blows toward (Wind_X, Wind_Y): name where it comes from.
      Value (P, "Wind", Img (Spd, 0) & " m/s from " & Compass (-Wx.Wind_X, -Wx.Wind_Y));
      if Weather_Bars and then S.Snow > 0.005 then
         Bar (P, "Snow on the ground", S.Snow / 0.5, Bar_Blue, Img (S.Snow * 100.0, 0) & " cm");
      end if;
      if Weather_Bars and then S.Ice > 0.01 then
         Bar (P, "Ice on the water", S.Ice, Bar_Blue, Img (S.Ice * 100.0, 0) & " %");
      end if;
      if Button (P, "||", On => Tools.Speed = 0, Width => 30.0) then
         Tools.Speed := 0;
      end if;
      if Button (P, "1x", On => Tools.Speed = 1, Width => 30.0) then
         Tools.Speed := 1;
      end if;
      if Button (P, "2x", On => Tools.Speed = 2, Width => 30.0) then
         Tools.Speed := 2;
      end if;
      if Button (P, "3x", On => Tools.Speed = 3, Width => 30.0) then
         Tools.Speed := 3;
      end if;
      Gap (P, 0.25);
      Label (P, "F1 keys  F2 survey  F3 debug", Ink_Dim);
      End_Panel (P);
   end Status_Panel;

   ------------------------------------------------------------------ notes

   --  What an order came to, said on screen for a few seconds (and the game
   --  puts it in the log): a refusal with its reason, a zone's size.
   procedure Say (Tools : in out Tool_State; S : String; Bad : Boolean := False) is
   begin
      Tools.Note := To_Line (S);
      Tools.Note_Bad := Bad;
      Tools.Note_Left := Note_S;
      Tools.Note_Count := Tools.Note_Count + 1;
   end Say;

   --  Text too long for a line, broken at its spaces over as many lines as
   --  it takes, each set in by Indent.
   procedure Wrapped (P : in out Panel; S : String; C : Color; Indent : String := "  ") is
      Room   : constant Float := Inner_W (P) - Text_Width (Indent);
      From   : Positive := S'First;
      Cut    : Natural;
   begin
      while From <= S'Last loop
         Cut := S'Last;
         if Text_Width (S (From .. S'Last)) > Room then
            Cut := From;                                   --  the last space that still fits
            for K in From .. S'Last loop
               exit when Text_Width (S (From .. K)) > Room;
               if S (K) = ' ' then
                  Cut := K;
               end if;
            end loop;
            if Cut = From then                             --  one long word: let Label cut it
               Cut := S'Last;
            end if;
         end if;
         Label (P, Indent & S (From .. (if Cut < S'Last then Cut - 1 else Cut)), C);
         From := Cut + 1;
      end loop;
   end Wrapped;

   --  At the foot of the screen, between the corner panels.
   procedure Note_Panel (Tools : in out Tool_State; Seconds : Float) is
      use Castle.Colony;
   begin
      --  Let an existing order or warning finish before announcing
      --  a return. Loading an active visit also arms this notice.
      case Counsel.Stage is
         when No_Word => Tools.Expect_Word := False;
         when On_Rounds | Returning_Word => Tools.Expect_Word := True;
         when Word_Ready | No_Contact =>
            if Tools.Expect_Word and then Tools.Note_Left <= 0.0 then
               Say (Tools, Castle.Views.Counsel_Text);
               Tools.Note_Left := 8.0;
               Tools.Expect_Word := False;
            end if;
      end case;
      if Tools.Note_Left <= 0.0 then
         return;
      end if;
      Tools.Note_Left := Tools.Note_Left - Seconds;
      declare
         T    : constant String := Str (Tools.Note);
         Full : constant Float := Screen_W / Scale;
         Wd   : constant Float :=
           Float'Max (80.0, Float'Min (Full - 2.0 * 162.0, Text_Width (T) / Scale + 12.0));
         P    : Panel := Begin_Panel (Float'Max (0.0, Float'Floor ((Full - Wd) / 2.0)), 6.0, Wd, From => Bottom_Left);
      begin
         Wrapped (P, T, (if Tools.Note_Bad then Ink_Bad else Ink), Indent => "");
         End_Panel (P);
      end;
   end Note_Panel;

   ------------------------------------------------------------------ orders

   --  Every order of the interface goes through the action table, and what
   --  comes of it is said.
   --  A tool that has done what it does once is put away: nothing in hand
   --  in the zoning state (Castle.Actions.Designate); the Path tool, as before, without it.
   procedure Rest (Tools : in out Tool_State) is
   begin
      Tools.Mode := (if Castle.Actions.Designate then Look else Path);
      Tools.Path_Started := False;
   end Rest;

   --  A row may join older housing or take ground from it. Compare the
   --  whole settlement's unstarted plots on either side of the order.
   function Plot_Change (Before, After : Natural) return String is
     (if Before = After then "No new plots."
      elsif Before < After then Img (After - Before) & (if After - Before = 1 then " new plot." else " new plots.")
      else Img (Before - After) & (if Before - After = 1 then " plot lost." else " plots lost."));

   function House_Limit (Missing : Natural) return String is
     ("House limit reached." & (if Missing = 0 then "" elsif Missing = 1 then " 1 home short."
                                else Missing'Image & " homes short."));

   function Housing_Advice (H : Castle.Colony.Housing_Outlook) return String is
     (if H.At_Limit then " " & House_Limit (H.Missing)
      elsif H.Missing = 0 then ""
      else " Zone for" & H.Missing'Image & (if H.Missing = 1 then " more home." else " more homes."));

   procedure Carry_Out (O : Castle.Actions.Order; Tools : in out Tool_State) is
      use Castle.Actions;
      Prior : constant Natural := (if O.What in Pull_Housing | Zone_Housing | Fill_Housing
                                   then Castle.Colony.Lot_Count else 0);
      R : Result;
   begin
      Perform (O, R);
      Tools.Last_Done := R.Done;
      case O.What is
         when Raise_Stake =>
            if R.Done then
               Say (Tools, (if O.As_Square then "the colony is founded: its square's middle at "
                            else "the homestake is raised at ")
                           & Img (Castle.Colony.Stake.X, 1) & ", " & Img (Castle.Colony.Stake.Y, 1));
               Rest (Tools);
            else
               Say (Tools, "no homestake there: " & Why_Not (O, R), Bad => True);
            end if;
         when Lay_Road =>
            if not R.Done then
               Say (Tools, "no road there: " & Why_Not (O, R), Bad => True);
            elsif Castle.Colony.Pull_Gave_Way > 0 then
               Say (Tools, "the road goes through the housing, which gave way under it");
            elsif Castle.Colony."/=" (R.Stopped, Castle.Colony.Not_Stopped) then
               Say (Tools, "the road stops here: " & Castle.Colony.Path_Stop_Words (R.Stopped, None_Laid => False),
                    Bad => True);
            elsif Path_Marks
              and then Road_Said (Road_Begin (O.From), Road_Pulled (Road_Begin (O.From), O.To).To, O.To) /= ""
            then
               Say (Tools, "road planned: "
                           & Road_Said (Road_Begin (O.From), Road_Pulled (Road_Begin (O.From), O.To).To, O.To),
                    Bad => True);
            end if;
         when Lay_Path =>
            if not R.Done then
               Say (Tools, "no path there: " & Why_Not (O, R), Bad => True);
            elsif Castle.Colony.Pull_Gave_Way > 0 then
               Say (Tools, "the path goes through the housing, which gave way under it");
            elsif Castle.Colony."/=" (R.Stopped, Castle.Colony.Not_Stopped) then
               --  (stopped short of where it was pointed: where a path cannot be laid, and why)
               Say (Tools, "the path stops here: " & Castle.Colony.Path_Stop_Words (R.Stopped, None_Laid => False),
                    Bad => True);
            elsif Path_Marks
              and then Path_Said (Path_Begin (O.From), Path_Reach (Path_Begin (O.From), O.To)) /= ""
            then
               --  (what of it the band will never lay, and why: his "terrain too steap that it wont draw on")
               Say (Tools, "path planned: " & Path_Said (Path_Begin (O.From), Path_Reach (Path_Begin (O.From), O.To)),
                    Bad => True);
            end if;
         when Zone_Stockpile | Place_Stockpile =>
            if R.Done then
               Say (Tools, "stockpile zoned:" & R.Count'Image & " cells");
               --  (placed once: the tool goes; put down whole, another can be: the tool stays in hand)
               if O.What = Place_Stockpile and then Tools.Mode = Stockpile and then not Castle.Colony.Box_Place then
                  Rest (Tools);
               end if;
            else
               Say (Tools, "no stockpile there: " & Why_Not (O, R), Bad => True);
            end if;
         when Place_Stable =>
            if R.Done then
               if Tools.Extending then
                  Say (Tools, "Enlarging the stable to" & Tools.Preview_Bays'Image & " stalls");
               else
                  Say (Tools, "Stable planned with" & Castle.Colony.Stable_Capacity (Castle.Colony.Zone_Count)'Image
                       & " stalls, cart yard and pasture");
               end if;
               if Tools.Mode = Stable then             --  (placed once: the tool goes)
                  Rest (Tools);
               end if;
            else
               Say (Tools, "no stable there: " & Why_Not (O, R), Bad => True);
            end if;
         when Zone_Stockyard | Place_Stockyard =>
            if R.Done then
               Say (Tools, "stockyard zoned:" & R.Count'Image & " places, closed until its storehouse stands");
               if Tools.Mode = Stockyard then          --  (zoned once: the tool goes)
                  Rest (Tools);
               end if;
            else
               Say (Tools, "no stockyard there: " & Why_Not (O, R), Bad => True);
            end if;
         when Unzone_Housing =>
            if R.Done then
               Say (Tools, "Unzoned" & R.Count'Image & (if R.Count = 1 then " column." else " columns.")
                           & (if R.Marked = 0 then "" elsif R.Marked = 1 then " 1 hovel marked for removal."
                              else R.Marked'Image & " hovels marked for removal.")
                           & (if Castle.Colony.Unzone_Lived_In > 0
                              then Castle.Colony.Unzone_Lived_In'Image
                                   & (if Castle.Colony.Unzone_Lived_In = 1 then " occupied lot kept." else " occupied lots kept.")
                              else "")
                           & Housing_Advice (Castle.Colony.Housing_Now));
            else
               Say (Tools, "nothing taken out: " & Why_Not (O, R), Bad => True);
            end if;
            if Tools.Mode = Unzone then
               Tools.Mode := Housing;
            end if;
         when Mark_Hovel =>
            if R.Done and then Castle.Colony.Fisheries.Hut_At (Castle.Colony.House_At (O.Hovel).Zone) = O.Hovel then
               Say (Tools, (if O.Marked then "Fisher's hut marked for removal." else "The fisher's hut stays."));
            elsif R.Done then
               Say (Tools, (if O.Marked then "Hovel marked for removal." else "The hovel stays.")
                           & Housing_Advice (Castle.Colony.Housing_Now));
            else
               Say (Tools, "a hovel that is lived in is not razed", Bad => True);
            end if;
         when Zone_Camp =>
            if R.Done then
               Say (Tools, "camp zoned at " & Img (Castle.Colony.Camp.X, 1) & ", " & Img (Castle.Colony.Camp.Y, 1));
               if Tools.Mode = Camp then
                  Rest (Tools);
               end if;
            else
               Say (Tools, "no camp there: " & Why_Not (O, R), Bad => True);
            end if;
         when Ask_For_Counsel =>
            if R.Done then
               Say (Tools, Castle.Views.Counsel_Text);
               Tools.Expect_Word := Castle.Colony.Counsel.Stage in Castle.Colony.On_Rounds | Castle.Colony.Returning_Word;
               if not Tools.Expect_Word then
                  Tools.Note_Left := 8.0;
               end if;
            else
               Say (Tools, Why_Not (O, R), Bad => True);
            end if;
         when Follow =>
            if R.Done then
               Tools.Follow := (if Tools.Follow = O.Whom then 0 else O.Whom);
            end if;
         when Zone_Housing | Fill_Housing | Pull_Housing =>
            if R.Done then
               declare
                  use type Castle.Colony.Pull_Rows;
                  H : constant Castle.Colony.Housing_Outlook := Castle.Colony.Housing_Now;
                  Pulled : constant Boolean := O.What = Pull_Housing;
                  Rows : constant String :=
                    (if Pulled and then Castle.Colony.Pull_Rows_Zoned = 2 then "Both sides zoned."
                     elsif Pulled and then O.Rows = Castle.Colony.Both_Sides then "One of two sides zoned."
                     elsif Castle.Colony.Housing_Joined > 0 then "Housing extended."
                     else "Housing zoned.");
               begin
                  Say (Tools, Rows & " " & Plot_Change (Prior, H.Plots)
                       & (if not Pulled then ""
                          elsif Castle.Colony.Pull_Path_M > 0.0 then Integer'Image (Integer (Castle.Colony.Pull_Path_M))
                            & " m of path to lay."
                          else " Existing path.")
                       & (if Pulled and then Castle.Colony.Pull_Gave_Way > 0 then " Path cuts housing." else "")
                       & (if R.Count = 0 and then O.What /= Fill_Housing and then not H.At_Limit then " Pull farther." else "")
                       & Housing_Advice (H));
               end;
            else
               Say (Tools, "No housing here. " & Capital (Why_Not (O, R)), Bad => True);
            end if;
         when Castle.Actions.Remove_Path =>
            Say (Tools, (if R.Done then "the path is removed:" & R.Count'Image & " m of it"
                         else "the path stays: " & Why_Not (O, R)), Bad => not R.Done);
         when Castle.Actions.Remove_Stockpile =>
            Say (Tools, (if not R.Done then Why_Not (O, R)
                         elsif O.Remove and then O.Pile <= Castle.Colony.Zone_Count
                           and then Castle.Colony."=" (Castle.Colony.Zone_At (O.Pile).Kind, Castle.Colony.Stable_Zone)
                         then "the stable is to go: its horses and carts are moved to the new one, then it is taken down"
                         elsif O.Remove and then O.Pile <= Castle.Colony.Zone_Count and then Castle.Colony.Zone_At (O.Pile).Yard
                         then "the stockyard is to go: its stores are moved to the new one, then it is taken down"
                         elsif O.Remove then "the stockpile is to go: what lies on it is carried off first"
                         else "the stockpile stays"), Bad => not R.Done);
         when Castle.Actions.Designate_Craft =>
            Say (Tools, (if not R.Done then "Choose a housing area"
                         elsif O.Crafts then "Craft quarter designated. The carpenter needs a croft and four logs."
                         else "Housing restored. Finished workbenches stay in their houses."), Bad => not R.Done);
         when Castle.Actions.Set_Strip_Length =>
            Say (Tools, (if not R.Done then Why_Not (O, R)
                         elsif O.Allow_Long then "New or unused strips may grow to " & Img (R.Count)
                           & " m. Planted strips stay in place."
                         else "New strips limited to " & Img (R.Count) & " m. Longer strips keep their length."),
                 Bad => not R.Done);
         when Castle.Actions.More_Strips =>
            Say (Tools, (if R.Done then "Looking for up to " & Img (R.Count) & " strips. Existing crops and paths stay in place."
                         else Why_Not (O, R)), Bad => not R.Done);
         when Castle.Actions.Keep_Bees =>
            Say (Tools, (if not R.Done then "Choose an active orchard."
                         elsif O.Install then "Apiary ordered. A woodworker needs a log and four open places together."
                         else "Apiary removed. Stored honey and wax stay here."), Bad => not R.Done);
         when Castle.Actions.Raise_Granary =>
            --  (said of what is there once the order is given: one not begun is gone at once, one part built goes on)
            Say (Tools, (if not R.Done then "No granary here: " & Why_Not (O, R) & "."
                         else (case Castle.Colony.Granary_At (O.Grain_Farm).Stage is
                                  when Castle.Colony.Not_Ordered => "The granary is given up.",
                                  when Castle.Colony.Clearing =>
                                    "Granary ordered. Its ground is cleared, then the builders raise it.",
                                  when Castle.Colony.Raising     => "The builders go on with the granary.",
                                  when Castle.Colony.In_Use      => "The granary stays.",
                                  when Castle.Colony.Emptying    =>
                                    "The granary is to come down. What it holds is carried out first.",
                                  when Castle.Colony.Coming_Down => "The granary is to come down.")), Bad => not R.Done);
         when Castle.Actions.Staff_Lake_Hut =>
            Say (Tools, (if not R.Done then Why_Not (O, R)
                         elsif O.Pause_Lake then "Lake work paused. A sleeping resident will leave after waking."
                         else "Fishing post open to a hunter."), Bad => not R.Done);
         when Castle.Actions.Order_Fisher_Hut =>
            Say (Tools, (if not R.Done then Why_Not (O, R)
                         elsif O.Cancel_Hut > 0 then "Hut order cancelled. The land is free."
                         else "Fisher's hut reserved by the lake."), Bad => not R.Done);
            if R.Done and then Tools.Mode = Fisher_Hut then
               Rest (Tools);
            end if;
         when Castle.Actions.Mark_Fishing =>
            Say (Tools, (if not R.Done then Why_Not (O, R)
                         elsif O.Cancel_Bank > 0 then "Fishing permission withdrawn."
                         elsif R.Count = 2 then "Bank marked. Two places to fish."
                         else "Bank marked. One place to fish."), Bad => not R.Done);
         when Castle.Actions.Designate_Stockpile =>
            Say (Tools, (if not R.Done then "Cannot change this stockpile. " & Why_Not (O, R)
                         else (case O.As_What is
                                  when Castle.Colony.Hunting_Lodge =>
                                    "Hunting lodge designated. Hunters will bring game back to the village.",
                                  when Castle.Colony.Orchard =>
                                    "Orchard designated. Gatherers will pick nearby apple trees in season.",
                                  when Castle.Colony.Farmstead =>
                                    "Farmstead designated. Porters will bring seed when there is room.",
                                  when Castle.Colony.Lumber_Yard =>
                                    (if Castle.Colony.Yard_Fires and then O.Yard <= Castle.Colony.Zone_Count
                                       and then Castle.Colony.Yard_Fire (O.Yard).Set
                                       and then not Castle.Colony.Yard_Fire (O.Yard).Built
                                     then "the stockpile is a lumber yard: a campfire is to be built in it"
                                     else "the stockpile is a lumber yard"),
                                  when Castle.Colony.No_Purpose =>
                                    "a stockpile like any other again")), Bad => not R.Done);
         when Give_Job | Make_Builder | Make_Stockman | Make_Carpenter | Make_Stockhand | Set_Reserve | Set_Winter_Store
            | Spare_Apples | Stock_Furniture
            | Castle.Actions.Spare_Deer =>
            if not R.Done then
               Say (Tools, Why_Not (O, R), Bad => True);
            end if;
      end case;
   end Carry_Out;

   --  The Remove tool's click at P: what lies there marked to go, or its
   --  mark lifted, by the orders the menus give; housing is taken out from
   --  there to a second click.  What cannot be removed is said.
   procedure Remove_Click (P : Vec3; Tools : in out Tool_State) is
      use Castle.Actions;
      use Castle.Colony;
      Z : constant Natural := Zone_On (P.X, P.Y);
      H : constant Natural := Hovel_At (P.X, P.Y);
      G : constant Natural := Granary_Of (Z);
   begin
      if Tools.Zone_Started then                 --  (housing being taken out: the other corner)
         Carry_Out ((What => Unzone_Housing, By => The_Player,
                     X0 => Tools.Zone_From.X, Y0 => Tools.Zone_From.Y, X1 => P.X, Y1 => P.Y), Tools);
         Tools.Zone_Started := False;
      elsif H > 0 then                           --  (only a hovel nobody owns: Carry_Out says so of another)
         Carry_Out ((What => Mark_Hovel, By => The_Player, Hovel => H, Marked => not House_At (H).Marked), Tools);
      elsif G > 0 and then not Zone_At (Z).Leaving and then House_Drawn_On (G, P.X, P.Y, 0.4) then
         --  (a granary, its eaves a block past its walls, and not the farmstead it stands on)
         Carry_Out ((What => Raise_Granary, By => The_Player, Grain_Farm => Z, Raise_It => House_At (G).Marked), Tools);
      elsif Z = 0 and then On_Path (P.X, P.Y) then
         Carry_Out ((What => Castle.Actions.Remove_Path, By => The_Player, Path_At => P), Tools);
      elsif Z = 0 then
         Say (Tools, "nothing here to remove", Bad => True);
      else
         case Zone_At (Z).Kind is
            when Stockpile_Zone =>
               if Zone_At (Z).Yard then
                  --  (his rule of 2026-11-28: its stores go to another stockyard, never out to a
                  --  stockpile: refused by the colony, in his words, until the replacement stands)
                  Carry_Out ((What => Castle.Actions.Remove_Stockpile, By => The_Player, Pile => Z, Remove => True), Tools);
               else
                  Carry_Out ((What => Castle.Actions.Remove_Stockpile, By => The_Player, Pile => Z,
                              Remove => not Zone_At (Z).Leaving), Tools);
               end if;
            when Habitation_Zone =>
               Tools.Zone_From := P;
               Tools.Zone_Started := True;
               Say (Tools, "housing is taken out from here: click the other corner");
            when Fisher_Zone =>
               Carry_Out ((What => Castle.Actions.Order_Fisher_Hut, By => The_Player, Hut_At => P,
                           Hut_Way => 0, Cancel_Hut => Z), Tools);
            when Stable_Zone =>
               --  (as the stockyard: refused by the colony until its replacement stands)
               Carry_Out ((What => Castle.Actions.Remove_Stockpile, By => The_Player, Pile => Z, Remove => True), Tools);
            when Castle.Colony.Camp_Zone =>
               Say (Tools, "the square is not removed", Bad => True);
         end case;
      end if;
   end Remove_Click;

   procedure Ground_Click (P : Vec3; Tools : in out Tool_State) is
      use Castle.Actions;
   begin
      case Tools.Mode is
         when Stake =>
            Carry_Out ((What => Raise_Stake, By => Castle.Colony.The_Player, Stake_At => P,
                        As_Square => Castle.Actions.Square_Stake, Stake_Way => Tools.Way), Tools);
         when Path =>
            --  (the line as it will be laid: straight or at 45 degrees, Castle.Actions.Path_Snap)
            if Tools.Path_Started then
               declare
                  To : constant Vec3 := Path_Reach (Tools.Path_From, P);
               begin
                  --  (ordered to where it is pointed: Perform reaches as Path_Reach does, and says what stopped it)
                  Carry_Out ((What => Lay_Path, By => Castle.Colony.The_Player, From => Tools.Path_From, To => P),
                             Tools);
                  if Tools.Last_Done then
                     Tools.Path_From := To;  --  (a stretch refused: the line goes on from where it had got to)
                  end if;
               end;
            else
               Tools.Path_From := Path_Begin (P);
            end if;
            Tools.Path_Started := True;
         when Road =>
            --  (as the path tool, by its middle line: Castle.Actions.Road_Pulled)
            if Tools.Path_Started then
               declare
                  To : constant Vec3 := Road_Pulled (Tools.Path_From, P).To;
               begin
                  Carry_Out ((What => Lay_Road, By => Castle.Colony.The_Player, From => Tools.Path_From, To => P),
                             Tools);
                  if Tools.Last_Done then
                     Tools.Path_From := To;
                  end if;
               end;
            else
               Tools.Path_From := Road_Begin (P);
            end if;
            Tools.Path_Started := True;
         when Stockpile =>
            if Castle.Colony.Box_Place then            --  (put down whole with its path, where it is held)
               Carry_Out ((What => Place_Stockpile, By => Castle.Colony.The_Player, Pile_At => P,
                           Pile_Way => Tools.Way), Tools);
            elsif Castle.Colony.One_Stockpile then
               Carry_Out ((What => Place_Stockpile, By => Castle.Colony.The_Player, Pile_At => P, Pile_Way => 0), Tools);
            elsif Tools.Zone_Started then
               Carry_Out ((What => Zone_Stockpile, By => Castle.Colony.The_Player,
                           X0 => Tools.Zone_From.X, Y0 => Tools.Zone_From.Y, X1 => P.X, Y1 => P.Y), Tools);
               Tools.Zone_Started := False;
            else
               Tools.Zone_From := P;
               Tools.Zone_Started := True;
            end if;
         when Stockyard =>
            if Castle.Colony.Yard_Box then             --  (put down whole with its path, where it is held)
               Carry_Out ((What => Place_Stockyard, By => Castle.Colony.The_Player, Pile_At => P,
                           Pile_Way => Tools.Way), Tools);
            elsif Tools.Zone_Started then
               Carry_Out ((What => Zone_Stockyard, By => Castle.Colony.The_Player,
                           X0 => Tools.Zone_From.X, Y0 => Tools.Zone_From.Y, X1 => P.X, Y1 => P.Y), Tools);
               Tools.Zone_Started := False;
            else
               Tools.Zone_From := P;
               Tools.Zone_Started := True;
            end if;
         when Fisher_Hut =>
            Carry_Out ((What => Order_Fisher_Hut, By => Castle.Colony.The_Player, Hut_At => P,
                        Hut_Way => Tools.Way, Cancel_Hut => 0), Tools);
         when Stable =>                                --  (put down whole with its path, where it is held)
            Carry_Out ((What => Place_Stable, By => Castle.Colony.The_Player, Pile_At => P,
                        Pile_Way => Tools.Way), Tools);
         when Camp =>
            Carry_Out ((What => Zone_Camp, By => Castle.Colony.The_Player, Fire_At => P), Tools);
         when Housing =>
            if Tools.Zone_Started and then Castle.Actions.Housing_Pull then
               Carry_Out ((What => Pull_Housing, By => Castle.Colony.The_Player, Begun => Tools.Zone_From,
                           Pulled_To => P, Rows => Castle.Colony.Pull_Rows'Val (Tools.Rows mod 3)), Tools);
               Tools.Zone_Started := False;
            elsif Tools.Zone_Started then
               Carry_Out ((What => Zone_Housing, By => Castle.Colony.The_Player,
                           X0 => Tools.Zone_From.X, Y0 => Tools.Zone_From.Y, X1 => P.X, Y1 => P.Y), Tools);
               Tools.Zone_Started := False;
            else
               Tools.Zone_From := P;
               Tools.Zone_Started := True;
            end if;
         when Unzone =>
            if Tools.Zone_Started then
               Carry_Out ((What => Unzone_Housing, By => Castle.Colony.The_Player,
                           X0 => Tools.Zone_From.X, Y0 => Tools.Zone_From.Y, X1 => P.X, Y1 => P.Y), Tools);
               Tools.Zone_Started := False;
            else
               Tools.Zone_From := P;
               Tools.Zone_Started := True;
            end if;
         when Remove =>
            Remove_Click (P, Tools);
         when Edit | Look =>
            null;
      end case;
   end Ground_Click;

   --  A choice of a menu: done at once, or (a path, a stockpile) begun here
   --  for the next click on the ground to finish.
   procedure Choose (C : Castle.Actions.Choice; Tools : in out Tool_State) is
      use Castle.Actions;
   begin
      if not C.Two_Point then
         Carry_Out (C.Todo, Tools);
      elsif C.Todo.What = Lay_Path then
         Tools.Mode := Path;
         Tools.Path_From := Path_Begin (C.Todo.From);
         Tools.Path_Started := True;
         Tools.Zone_Started := False;
      elsif C.Todo.What = Place_Stockpile then    --  (a box to put down: taken in hand, the next click puts it)
         Tools.Mode := Stockpile;
         Tools.Zone_Started := False;
         Tools.Path_Started := False;
      elsif C.Todo.What = Place_Stockyard then    --  (the stockyard's box likewise)
         Tools.Mode := Stockyard;
         Tools.Zone_Started := False;
         Tools.Path_Started := False;
      elsif C.Todo.What = Order_Fisher_Hut then
         Tools.Mode := Fisher_Hut;
         Tools.Zone_Started := False;
         Tools.Path_Started := False;
         Tools.Way := C.Todo.Hut_Way;
      elsif C.Todo.What = Place_Stable then       --  (and the stable's)
         Tools.Mode := Stable;
         Tools.Zone_Started := False;
         Tools.Path_Started := False;
      elsif C.Todo.What = Raise_Stake then        --  (the square: taken in hand, to be turned and put down)
         Tools.Mode := Stake;
      elsif C.Todo.What = Pull_Housing then       --  (housing with its path: begun there, the next click pulls it)
         Tools.Mode := Housing;
         Tools.Zone_From := C.Todo.Begun;
         Tools.Zone_Started := True;
         Tools.Path_Started := False;
      elsif C.Todo.What in Zone_Stockpile | Zone_Housing | Zone_Stockyard | Unzone_Housing then
         Tools.Mode := (if C.Todo.What = Zone_Housing then Housing
                        elsif C.Todo.What = Unzone_Housing then Unzone
                        elsif C.Todo.What = Zone_Stockyard then Stockyard else Stockpile);
         Tools.Zone_From := (C.Todo.X0, C.Todo.Y0, 0.0);
         Tools.Zone_Started := True;
         Tools.Path_Started := False;
      end if;
   end Choose;

   --  A menu's choices as buttons: one to a line, the one that already
   --  holds lit; a step down and up as a minus and a plus before their
   --  label.  Chose: one that ends a menu was taken (a step does not).
   --  From .. To: only those of the menu's choices.
   procedure Lay_Choices (P : in out Panel; M : Castle.Actions.Menu; Tools : in out Tool_State; Chose : out Boolean;
                          Width : Float := 0.0; From : Positive := 1; To : Natural := Natural'Last)
   is
      use Castle.Actions;
      K : Positive := From;
   begin
      Chose := False;
      while K <= Natural'Min (M.N, To) loop
         if M.Items (K).Step = Fewer and then K < M.N and then M.Items (K + 1).Step = More then
            if Button (P, "-", Width => 14.0) then
               Choose (M.Items (K), Tools);
            end if;
            if Button (P, "+", Width => 14.0) then
               Choose (M.Items (K + 1), Tools);
            end if;
            Beside (P, Str (M.Items (K).Label));
            Same_Line_End (P);
            K := K + 2;
         else
            if Button (P, Str (M.Items (K).Label), On => M.Items (K).Is_Now, Width => Width) then
               Choose (M.Items (K), Tools);
               Chose := True;
            end if;
            K := K + 1;
         end if;
      end loop;
   end Lay_Choices;

   --  A whole menu where there is room for Room lines.  One that fits is
   --  laid as ever; a longer one scrolls as the band's list does, Top of
   --  its lines passed.  At least as many are shown as the wheel goes by at
   --  once, or it would step over some.
   procedure Lay_Menu (P : in out Panel; M : Castle.Actions.Menu; Tools : in out Tool_State; Room : Natural;
                       Top : in out Natural; Chose : out Boolean)
   is
      use type Castle.Actions.Step_Kind;
      Lines : Natural := 0;
   begin
      for K in 1 .. M.N loop                      --  (a step up is on the line of its step down)
         Lines := Lines + Boolean'Pos (M.Items (K).Step /= Castle.Actions.More);
      end loop;
      if Lines <= Room then
         Lay_Choices (P, M, Tools, Chose);
         return;
      end if;
      Chose := False;
      declare
         L    : List := Begin_List (P, Lines, Integer'Max (Wheel_Rows, Room), 16.0, Top);
         Line : Natural := 0;
         Took, Unused_Hot : Boolean;
      begin
         for K in 1 .. M.N loop
            if M.Items (K).Step /= Castle.Actions.More then
               Line := Line + 1;
               if Line in First (L) .. Last (L) then
                  Unused_Hot := Row (P, L, Line);
                  Lay_Choices (P, M, Tools, Took, From => K, To => K);
                  Chose := Chose or else Took;
               end if;
            end if;
         end loop;
         End_List (P, L);
      end;
   end Lay_Menu;

   ------------------------------------------------------------------ sheets

   --  A sheet's lines in a panel: a name and its value on a line (the value
   --  on a line of its own when both will not fit), a bar where there is
   --  one.  What the player's character could not know comes last, under a
   --  rule, so the development view shows it and says so.
   procedure Lay_Sheet (P : in out Panel; S : Castle.Views.Sheet) is
      procedure Line (R : Castle.Views.Row) is
         C  : constant Color :=
           (case R.Shade is
               when Castle.Views.Plain | Castle.Views.Good => Ink,
               when Castle.Views.Dim => Ink_Dim,
               when Castle.Views.Bad => Ink_Bad);
         N  : constant String := Str (R.Name);
         V  : constant String := Str (R.Value);
      begin
         if R.Bar >= 0.0 then
            Bar (P, N, R.Bar,
                 (case R.Shade is
                     when Castle.Views.Bad => Bar_Red, when Castle.Views.Dim => Bar_Amber, when others => Bar_Green),
                 V);
         elsif Text_Width (N) + Text_Width (V) + 6.0 * Scale <= Inner_W (P) then
            Value (P, N, V, C);
         else
            Label (P, N, Ink_Dim);
            Wrapped (P, V, C);
         end if;
      end Line;
      Hidden : Natural := 0;
   begin
      if S.Note.N > 0 then
         Label (P, Str (S.Note), Ink_Dim);
      end if;
      for K in 1 .. S.N loop
         if S.Rows (K).Known then
            Line (S.Rows (K));
         else
            Hidden := Hidden + 1;
         end if;
      end loop;
      if Hidden > 0 then
         Separator (P);
         for K in 1 .. S.N loop
            if not S.Rows (K).Known then
               Line (S.Rows (K));
            end if;
         end loop;
      end if;
   end Lay_Sheet;

   ------------------------------------------------------------------ the context menu

   type Menu_State is record
      Open   : Boolean := False;
      X, Y   : Float := 0.0;                  --  where it was opened (pixels)
      On     : Castle.Pick.Thing;             --  what it is about
      Target : Castle.Actions.Target;
      Top    : Natural := 0;                  --  lines scrolled past, where it has more than the window has room for
   end record;
   The_Menu : Menu_State;

   function Menu_Open return Boolean is (The_Menu.Open);
   function Menu_On return Castle.Pick.Thing is
     (if The_Menu.Open then The_Menu.On else (others => <>));

   --  The top of the block a ray went into: the ground a click lands on.
   function Top_Of (H : Castle.World_Blocks.Hit) return Vec3 is
     (((Float (H.X) + 0.5) * 0.25, (Float (H.Y) + 0.5) * 0.25, Float (H.Z + 1) * 0.25));

   function Ground_Target (T : Castle.Pick.Thing) return Castle.Actions.Target is
     ((Kind => Castle.Actions.The_Ground, Index => 0, Point => Top_Of (T.Ground)));

   function Target_Of (T : Castle.Pick.Thing) return Castle.Actions.Target is
      use Castle.Pick;
   begin
      case T.Kind is
         when A_Person =>
            return (Castle.Actions.A_Person, T.Index, T.Point);
         when A_Deer =>
            return (Castle.Actions.A_Deer, T.Index, T.Point);
         when A_Zone =>
            if Castle.Colony."=" (Castle.Colony.Zone_At (T.Index).Kind, Castle.Colony.Stockpile_Zone) then
               return (Castle.Actions.A_Stockpile, T.Index, T.Point);
            end if;
            return Ground_Target (T);            --  nothing to do to the camp yet: its ground's menu
         when A_House =>
            if T.Index in 1 .. Castle.Colony.House_Count then
               declare
                  Z : constant Natural := Castle.Colony.House_At (T.Index).Zone;
               begin
                  if Castle.Colony.Granary_Of (Z) = T.Index then
                     return (Castle.Actions.A_Stockpile, Z, T.Point);
                  elsif Castle.Views.Is_Fisher_Lot (Z) then
                     --  The ray through a detached roof can meet ground
                     --  beyond the lot or even on the water.
                     return (Castle.Actions.The_Ground, Z, Castle.Colony.Fisheries.Site_At (Z).Centre);
                  end if;
               end;
            end if;
            return Ground_Target (T);
         when A_Block | A_Cart | Nothing =>               --  (nor to the cart)
            return Ground_Target (T);
      end case;
   end Target_Of;

   function Half_Drawn (Tools : Tool_State) return Boolean is (Tools.Path_Started or else Tools.Zone_Started);

   procedure Open_Menu (T : Castle.Pick.Thing; Target : Castle.Actions.Target; X, Y : Float) is
   begin
      The_Menu := (Open => True, X => X, Y => Y, On => T, Target => Target, Top => 0);
   end Open_Menu;

   procedure Point
     (Under         : Castle.Pick.Thing;
      X, Y          : Float;
      Clicked       : Boolean;
      Right_Clicked : Boolean;
      Tools         : in out Tool_State;
      For_World     : out Boolean)
   is
      use Castle.Pick;
      use type Castle.Actions.Target_Kind;
   begin
      For_World := Clicked and then not Castle.UI.Wants_Mouse;
      if The_Menu.Open and then (Clicked or else Right_Clicked) and then not Castle.UI.Over_Popup then
         The_Menu.Open := False;                 --  a click away closes it,
         For_World := False;                     --  and goes no further
      end if;
      if Right_Clicked and then not Castle.UI.Wants_Mouse
        and then (Under.Kind /= Nothing or else Under.Ground.Found)
      then
         declare
            T : constant Castle.Actions.Target := Target_Of (Under);
         begin
            --  An indexed ground target already has a surveyed point,
            --  even if the ray through its roof ends in the sky.
            if T.Kind /= Castle.Actions.The_Ground or else T.Index > 0 or else Under.Ground.Found then
               if Castle.Actions.Menu_For (Castle.Colony.The_Player, T).N > 0
                 or else (T.Kind = Castle.Actions.The_Ground and then Half_Drawn (Tools))
               then
                  Open_Menu (Under, T, X, Y);
               end if;
            end if;
         end;
      end if;
   end Point;

   function Cancel (Tools : in out Tool_State) return Boolean is
   begin
      if The_Menu.Open then
         The_Menu.Open := False;
         return True;
      elsif Half_Drawn (Tools) then
         Tools.Path_Started := False;
         Tools.Zone_Started := False;
         Tools.Preview_Homes.Ready := False;
         return True;
      elsif Castle.Actions.Designate and then Tools.Designating then
         if Tools.Mode not in Look | Edit then   --  (the tool in hand put away,
            Tools.Mode := Look;
         else                                    --  then the zoning state left)
            Tools.Mode := Look;
            Tools.Designating := False;
         end if;
         return True;
      elsif (Tools.Mode = Stockpile and then Castle.Colony.Box_Place)       --  (a box held: put away)
        or else (Tools.Mode = Stockyard and then Castle.Colony.Yard_Box)
        or else Tools.Mode in Stable | Fisher_Hut
      then
         Rest (Tools);
         return True;
      end if;
      return False;
   end Cancel;

   procedure Menu_Popup (Tools : in out Tool_State) is
      use Castle.Actions;
      M     : Menu := Menu_For (Castle.Colony.The_Player, The_Menu.Target);
      On_Ground : constant Boolean := The_Menu.Target.Kind = The_Ground;
      Extra : constant Boolean := On_Ground and then Half_Drawn (Tools);
      Here  : constant Vec3 := The_Menu.Target.Point;
      Chose : Boolean := False;
   begin
      if M.N = 0 and then not Extra then
         The_Menu.Open := False;
         return;
      end if;
      for K in 1 .. M.N loop                      --  whom the eye follows is the interface's to know
         if M.Items (K).Todo.What = Follow then
            M.Items (K).Is_Now := Tools.Follow > 0 and then Tools.Follow = M.Items (K).Todo.Whom;
         end if;
      end loop;
      declare
         P : Panel := Begin_Popup
           (The_Menu.X, The_Menu.Y,
            Float'Min (Screen_W / Scale - 4.0,    --  (never wider than the window)
                       (case The_Menu.Target.Kind is
                           when A_Person    => (if Castle.Colony.Skills then 136.0 else 96.0),
                           when A_Stockpile => 192.0,    --  (its longest labels whole beside a scroll bar)
                           when others      => 150.0)),
            Str (M.Title));
      begin
         if Extra and then Tools.Path_Started then          --  a path line on the go: on to here, or done
            if Button (P, "Path to here") then
               declare
                  To : constant Vec3 := Path_Reach (Tools.Path_From, Here);
               begin
                  Carry_Out ((What => Lay_Path, By => Castle.Colony.The_Player, From => Tools.Path_From, To => Here),
                             Tools);
                  if Tools.Last_Done then
                     Tools.Path_From := To;
                  end if;
               end;
               Chose := True;
            end if;
            if Button (P, "End the path") then
               Tools.Path_Started := False;
               Chose := True;
            end if;
            Separator (P);
         elsif Extra and then Tools.Zone_Started and then Tools.Mode = Housing then
            if Button (P, "Housing to here") then
               if Castle.Actions.Housing_Pull then
                  Carry_Out ((What => Pull_Housing, By => Castle.Colony.The_Player, Begun => Tools.Zone_From,
                              Pulled_To => Here, Rows => Castle.Colony.Pull_Rows'Val (Tools.Rows mod 3)), Tools);
               else
                  Carry_Out ((What => Zone_Housing, By => Castle.Colony.The_Player,
                              X0 => Tools.Zone_From.X, Y0 => Tools.Zone_From.Y, X1 => Here.X, Y1 => Here.Y), Tools);
               end if;
               Tools.Zone_Started := False;
               Chose := True;
            end if;
            if Button (P, "Cancel the housing") then
               Tools.Zone_Started := False;
               Chose := True;
            end if;
            Separator (P);
         elsif Extra and then Tools.Zone_Started and then Tools.Mode in Unzone | Remove then
            if Button (P, "Take housing out to here") then
               Carry_Out ((What => Unzone_Housing, By => Castle.Colony.The_Player,
                           X0 => Tools.Zone_From.X, Y0 => Tools.Zone_From.Y, X1 => Here.X, Y1 => Here.Y), Tools);
               Tools.Zone_Started := False;
               Chose := True;
            end if;
            if Button (P, "Cancel") then
               Tools.Zone_Started := False;
               if Tools.Mode = Unzone then
                  Tools.Mode := Housing;
               end if;
               Chose := True;
            end if;
            Separator (P);
         elsif Extra and then Tools.Zone_Started and then Tools.Mode = Stockyard then
            if Button (P, "Stockyard to here") then
               Carry_Out ((What => Zone_Stockyard, By => Castle.Colony.The_Player,
                           X0 => Tools.Zone_From.X, Y0 => Tools.Zone_From.Y, X1 => Here.X, Y1 => Here.Y), Tools);
               Tools.Zone_Started := False;
               Chose := True;
            end if;
            if Button (P, "Cancel the stockyard") then
               Tools.Zone_Started := False;
               Chose := True;
            end if;
            Separator (P);
         elsif Extra and then Tools.Zone_Started then
            if Button (P, "Stockpile to here") then
               Carry_Out ((What => Zone_Stockpile, By => Castle.Colony.The_Player,
                           X0 => Tools.Zone_From.X, Y0 => Tools.Zone_From.Y, X1 => Here.X, Y1 => Here.Y), Tools);
               Tools.Zone_Started := False;
               Chose := True;
            end if;
            if Button (P, "Cancel the stockpile") then
               Tools.Zone_Started := False;
               Chose := True;
            end if;
            Separator (P);
         end if;
         declare
            Took : Boolean;
         begin
            Lay_Menu (P, M, Tools, Lines_Left (P), The_Menu.Top, Took);
            Chose := Chose or else Took;
         end;
         End_Popup (P);
      end;
      if Chose then
         The_Menu.Open := False;
      end if;
   end Menu_Popup;

   ------------------------------------------------------------------ the band

   Row_Hover : Natural := 0;    --  the member whose row of the list the cursor is on, this frame

   --  Everyone in the band, a line each: the name (follow them), the job
   --  (its menu: the one a right click on the person gives), what it is
   --  doing.  The cursor on a line shows the person's tooltip.
   --  The cursor is on member I's line of a list: its tooltip, and its menu
   --  on a right click (the one a right click on the person gives).
   procedure On_Row (I : Positive; S : Status) is
   begin
      Row_Hover := I;
      if S.Right_Click then
         Open_Menu ((Kind => Castle.Pick.A_Person, Index => I, others => <>),
                    (Castle.Actions.A_Person, I, (0.0, 0.0, 0.0)), S.Mouse_X, S.Mouse_Y);
      end if;
   end On_Row;

   procedure People_List (P : in out Panel; S : Status; Tools : in out Tool_State; Top_Y : Float) is
      use Castle.Colony;
      Row_H : constant := 16.0;
      --  as many as the tunable says, or as fit above the foot of the window
      Room  : constant Float := Screen_H - Top_Y - 8.0 * Scale;
      Fit_N : constant Integer := Integer (Float'Floor (Room / (Row_H * Scale)));
      L : List := Begin_List (P, Members, Integer'Max (3, Integer'Min (Band_Rows, Fit_N)), Row_H, Tools.Band_Top);
   begin
      for I in First (L) .. Last (L) loop
         declare
            Hot : constant Boolean := Row (P, L, I);
            V   : constant Person_View := Person (I);
         begin
            if Button (P, Name_Of (I), On => Tools.Follow = I, Width => 60.0) then
               Carry_Out ((What => Castle.Actions.Follow, By => The_Player, Whom => I, Job => Unassigned), Tools);
            end if;
            if V.Dead then
               Beside (P, Castle.Colony.Status (I), Ink_Bad);
            else
               --  (wide enough for "Woodcutter" where the names are the design document's: Castle.Actions.Document_Names)
               if Button (P, Castle.Views.Job_Label (I),
                          Width => (if Castle.Actions.Document_Names then 66.0 else 56.0))
               then
                  Open_Menu ((Kind => Castle.Pick.A_Person, Index => I, others => <>),
                             (Castle.Actions.A_Person, I, (0.0, 0.0, 0.0)), S.Mouse_X, S.Mouse_Y);
               end if;
               Beside (P, Castle.Colony.Status (I), (if V.Starving or else V.Fending then Ink_Bad else Ink_Dim));
            end if;
            if Hot then
               On_Row (I, S);
            end if;
         end;
      end loop;
      End_List (P, L);
   end People_List;

   --  Everyone's level in each working skill, a line each: bright where
   --  the person learns that skill fast, dim where slowly, boxed where it
   --  is the skill of the job it has.  A line shows the person's tooltip
   --  and takes a right click, as in the Band tab.
   procedure Skills_Table (P : in out Panel; S : Status; Tools : in out Tool_State; Top_Y : Float) is
      use Castle.Colony;
      Row_H  : constant := 13.0;
      --  (with the design document's names the job's column is wide enough for "Woodcutter", and the name's gives
      --  it the room: the two together are as wide as before, so the skills' columns stand where they stood)
      Name_W : constant Float := (if Castle.Actions.Document_Names then 50.0 else 60.0);
      Job_W  : constant Float := (if Castle.Actions.Document_Names then 66.0 else 56.0);
      Col_W  : constant := 30.0;
      function Col_X (K : Working_Skill) return Float is
        (Name_W + 4.0 + Job_W + 4.0 + Float (Skill_Kind'Pos (K)) * (Col_W + 4.0));
   begin
      if not Skills then
         Label (P, "Skills are off: everyone works at the one pace", Ink_Dim);
         return;
      end if;
      Column_Text (P, 0.0, Name_W, "Name", Ink_Dim);
      Column_Text (P, Name_W + 4.0, Job_W, "Job", Ink_Dim);
      for K in Working_Skill loop
         declare
            Head : constant String := Castle.Actions.Skill_Shown (K);   --  ("Wood", "Haul": Castle.Actions.Document_Skills)
         begin
            Column_Text (P, Col_X (K), Col_W, Head (Head'First .. Head'First + 3), Ink_Dim, Right);
         end;
      end loop;
      Next_Line (P, 12.0);
      declare
         Room  : constant Float := Screen_H - Top_Y - (8.0 + 12.0 + 14.0) * Scale;
         Fit_N : constant Integer := Integer (Float'Floor (Room / (Row_H * Scale)));
         L : List := Begin_List (P, Members, Integer'Max (3, Integer'Min (Band_Rows + 4, Fit_N)), Row_H,
                                 Tools.Skills_Top);
      begin
         for I in First (L) .. Last (L) loop
            declare
               Hot : constant Boolean := Row (P, L, I);
               V   : constant Person_View := Person (I);
            begin
               Column_Text (P, 0.0, Name_W, Name_Of (I), (if V.Dead then Ink_Bad else Ink), Drop => 1.0);
               Column_Text (P, Name_W + 4.0, Job_W, (if V.Dead then "dead" else Castle.Views.Job_Label (I)), Ink_Dim,
                            Drop => 1.0);
               if not V.Dead then
                  for K in Working_Skill loop
                     Column_Text
                       (P, Col_X (K), Col_W, Castle.Actions.Level_Number (V.Level (K)),
                        (if V.Aptitude (K) >= Castle.Views.Apt_From then Ink_Strong
                         elsif V.Aptitude (K) < Castle.Views.Slow_Below then Ink_Dim else Ink),
                        Right, Drop => 1.0,
                        Back => (if Has_Skill (V.Job) and then Job_Skill (V.Job) = K then Button_Hot else 0));
                  end loop;
               end if;
               if Hot then
                  On_Row (I, S);
               end if;
            end;
         end loop;
         End_List (P, L);
      end;
      Label (P, "bright: learns it fast; dim: slowly; boxed: its job's", Ink_Dim);
   end Skills_Table;

   --  What is stored, against what is asked to be kept, and each stockpile
   --  by its own count.
   procedure Stores_Tab_Body (P : in out Panel) is
      use Castle.Colony;
      Shown  : Natural := 0;
      Piles  : Natural := 0;
   begin
      if Cell_Count = 0 then
         Label (P, "No stockpile zoned", Ink_Dim);
      end if;
      --  the demand table: what the stores have of what is asked, and by whom
      Lay_Sheet (P, Castle.Views.Demand);
      if Winter_Hold_Lifted then
         Value (P, "Winter hold lifted", Img (Winter_Store) & "d order");
      elsif Winter_Store > 0 then
         Value (P, "Held for winter", Img (Store_Held_Days, 1) & " of " & Img (Winter_Store)
                & (if Winter_Store = 1 then " day" else " days"));
         if Stored (Meat) > 0 then
            Value (P, "Meat held for winter", Img (Winter_Held (Meat)) & " of " & Img (Stored (Meat)));
         end if;
      end if;
      if Trees_Felled > 0 or else Logs_Lying > 0 then
         Value (P, "Felled", Img (Trees_Felled) & (if Trees_Felled = 1 then " tree, " else " trees, ")
                & Img (Logs_Lying) & " logs lying");
      end if;
      for Z in 1 .. Zone_Count loop
         if Zone_At (Z).Kind = Stockpile_Zone and then Zone_At (Z).Blocks > 0 then      --  (not one removed)
            Piles := Piles + 1;
            if Shown < 3 then
               Shown := Shown + 1;
               Separator (P);
               declare
                  Sheet : constant Castle.Views.Sheet := Castle.Views.Zone (Z);
               begin
                  if Farm_Groups (Z) > 1 then
                     --  The Stores tab stacks up to three piles. The farm's
                     --  own tooltip lists the work on each strip.
                     Value (P, "Farmstead " & Img (Z), Castle.Views.Value_Of (Sheet, "Survey"));
                     Value (P, "New strips", Castle.Views.Value_Of (Sheet, "New strips"));
                     Value (P, "For sowing", Castle.Views.Value_Of (Sheet, "For sowing"));
                     declare
                        Goods : constant Per_Kind := Zone_At (Z).Holds;
                     begin
                        Wrapped (P, Img (Goods (Grain)) & " grain, " & Img (Goods (Vegetables)) & " vegetables, "
                                   & Img (Goods (Straw)) & " straw, " & Img (Goods (Hay)) & " hay", Ink, "");
                     end;
                     if Castle.Views.Row_Named (Sheet, "Fields") > 0 then
                        Label (P, Castle.Views.Value_Of (Sheet, "Fields"), Ink_Dim);
                     end if;
                  else
                     Lay_Sheet (P, (Sheet with delta Note => To_Line ("Stockpile, " & Str (Sheet.Note))));
                  end if;
               end;
            end if;
         end if;
      end loop;
      if Piles > Shown then
         Label (P, "and " & Img (Piles - Shown) & " more (point at one)", Ink_Dim);
      end if;
   end Stores_Tab_Body;

   Orders_Top : Natural := 0;   --  lines of the Orders tab's stores scrolled past, where they have not room for all

   --  Keep two scroll rows even in a short window. If the protections
   --  would fall off the bottom, put them to the right of the stores.
   procedure Orders_Tab_Body (P : in out Panel; Tools : in out Tool_State) is
      use Castle.Actions;
      use Castle.Colony;
      Under : constant := 29.0;     --  a gap of 2, the heading and one row of buttons
      Wide  : constant := 96.0;
      Took  : Boolean;

      procedure Stores (Box : in out Panel; Below : Float) is
      begin
         Label (Box, "Keep in store", Ink_Dim);
         Lay_Menu (Box, Menu_For (The_Player, (A_Stockpile, 0, (0.0, 0.0, 0.0))),
                   Tools, Lines_Left (Box, Below), Orders_Top, Took);
      end Stores;

      procedure Protect (Box : in out Panel) is
      begin
         Label (Box, "Protect", Ink_Dim);
         Lay_Choices (Box, Menu_For (The_Player, (The_Colony, 0, (0.0, 0.0, 0.0))), Tools, Took, Width => Wide);
      end Protect;
   begin
      if Lines_Left (P, Below => Line_H / Scale + Under) >= Wheel_Rows then
         Stores (P, Under);
         Gap (P, 0.2);
         Protect (P);
      else
         declare
            A, B : Panel;
         begin
            Split_Row (P, A, B, Right_W => Wide);
            Stores (A, 0.0);
            Protect (B);
            End_Row (P, A, B);
         end;
      end if;
   end Orders_Tab_Body;

   procedure Band_Panel (S : Status; Tools : in out Tool_State) is
      use Castle.Colony;
      Room : constant Float := Screen_H / Scale - Last_Bottom - 4.0;
      --  Inside a plain panel: tabs, one heading and a wheel step of
      --  rows, with 5 above and 6 below. The title and its gap add 17.
      Bare : constant := 5.0 + 19.0 + 11.0 + 16.0 * Float (Wheel_Rows) + 6.0;
      Title   : constant Boolean := Tools.Tab /= Orders_Tab or else Room >= Bare + 17.0;
      Summary : constant Boolean := Tools.Tab /= Orders_Tab or else Room >= Bare + 17.0 + 22.0;
      --  Tighten both gaps in the shortest case to cover rounding at fractional scales.
      Space : constant Float := (if Title then 4.0 else 2.0);
      P : Panel := Begin_Panel (6.0, Last_Bottom + Space, 300.0,
                                (if Title then "The band (" & Img (Living)
                                   & (if Deaths > 0 then " living, " & Img (Deaths) & " dead" else "") & ")"
                                 else ""), From => Top_Right);
   begin
      if Needs and then Summary then
         declare
            Hungry_N, Asleep_N, Cold_N : Natural := 0;
         begin
            for I in 1 .. Members loop
               if Hungry (I) then
                  Hungry_N := Hungry_N + 1;
               end if;
               if Asleep (I) then
                  Asleep_N := Asleep_N + 1;
               end if;
               if Cold (I) then
                  Cold_N := Cold_N + 1;
               end if;
            end loop;
            Value (P, "Food", Img (Food_Days, 1) & " days" & (if Hungry_N > 0 then ", " & Img (Hungry_N) & " hungry"
                                                              else "")
                   & (if Asleep_N > 0 then ", " & Img (Asleep_N) & " asleep" else "")
                   & (if Cold_N > 0 then ", " & Img (Cold_N) & " cold" else ""),
                   (if Hungry_N > 0 or else Cold_N > 0 then Ink_Bad else Ink));
            Value (P, "Confidence", Img (Integer (100.0 * Confidence)) & " %",
                   (if Confidence < 0.4 or else Deaths > 0 then Ink_Bad else Ink));
         end;
      end if;
      if Title then
         Gap (P, 0.15);
      end if;
      if Tab (P, "Band", Tools.Tab = People_Tab) then
         Tools.Tab := People_Tab;
      end if;
      if Tab (P, "Stores", Tools.Tab = Stores_Tab) then
         Tools.Tab := Stores_Tab;
      end if;
      if Tab (P, "Camp", Tools.Tab = Camp_Tab) then
         Tools.Tab := Camp_Tab;
      end if;
      if Tab (P, "Orders", Tools.Tab = Orders_Tab) then
         Tools.Tab := Orders_Tab;
      end if;
      if Tab (P, "Skills", Tools.Tab = Skills_Tab) then
         Tools.Tab := Skills_Tab;
      end if;
      End_Tabs (P, Space);
      case Tools.Tab is
         when People_Tab =>
            if Household_Start then
               for I in 1 .. Members loop
                  if Role_Of (I) = Priest and then not Dead (I) then
                     if Button (P, "Find priest", Width => 70.0) then
                        Tools.Band_Top := I - 1;
                     end if;
                     Beside (P, Name_Of (I), Ink_Dim);
                     exit;
                  end if;
               end loop;
            end if;
            People_List (P, S, Tools, Top_Y => Cursor_Y (P));
         when Stores_Tab =>
            Stores_Tab_Body (P);
         when Camp_Tab =>
            if Has_Camp then
               Lay_Sheet (P, Castle.Views.Zone (Camp_Zone));
            else
               Label (P, "No camp zoned", Ink_Dim);
               Label (P, "(Campfire in the tools, or right click the ground)", Ink_Dim);
            end if;
         when Skills_Tab =>
            Skills_Table (P, S, Tools, Top_Y => Cursor_Y (P));
         when Orders_Tab =>
            Orders_Tab_Body (P, Tools);
      end case;
      End_Panel (P);
   end Band_Panel;

   ------------------------------------------------------------------ what the cursor is on

   --  A pause lets the planner count the next homes in their actual
   --  order. While moving, never quote a count from an earlier strip.
   procedure Housing_Tip (Tools : Tool_State) is
      V : Castle.Colony.Housing_Survey renames Tools.Preview_Homes;
      H : Castle.Colony.Housing_Outlook renames V.Outlook;
      Both : constant Boolean := Tools.Rows mod 3 = 2;
      P : Panel := Begin_Tip (190.0, (if not V.Ready or else not Both then "Housing"
                                     elsif V.Rows = 2 then "Housing on both sides"
                                     else "Only one side fits"));
   begin
      if not V.Ready then
         Wrapped (P, "Pull to set the length. Pause to count plots.", Ink_Dim, Indent => "");
      else
         Wrapped (P, Plot_Change (V.Prior, H.Plots) & H.Plots'Image & " free in all.", Ink, Indent => "");
         if H.Waiting > 0 then
            Wrapped (P, Img (H.Waiting)
                     & (if not Castle.Colony.Household_Start then " waiting."
                        elsif H.Waiting = 1 then " household waiting." else " households waiting.")
                     & (if H.Under_Way > 0 then " Building for" & H.Under_Way'Image & "." else ""),
                     Ink_Dim, Indent => "");
         end if;
         if H.At_Limit then
            Wrapped (P, House_Limit (H.Missing), Ink_Strong, Indent => "");
         elsif H.Missing > 0 then
            Wrapped (P, "Still need room for" & H.Missing'Image
                     & (if H.Missing = 1 then " home." else " homes."), Ink_Strong, Indent => "");
            Wrapped (P, (if Both then "Extend this street or start another."
                         else "Pull farther or try both sides (Z/X)."), Ink_Dim, Indent => "");
         elsif H.Waiting > 0 then
            Wrapped (P, "Room for everyone.", Ink_Strong, Indent => "");
         end if;
      end if;
      End_Tip (P);
   end Housing_Tip;

   --  The tooltip of what the cursor rests on: a person (in the world, or
   --  on its line of the band's list), a zone, a deer.
   procedure Tip_Panel (S : Status; Tools : Tool_State; Warning : String) is
      use Castle.Pick;
      Bays : constant Natural := (if Tools.Mode = Stable and then not Castle.UI.Wants_Mouse then Tools.Preview_Bays else 0);
      function Bank_Key return Natural is
      begin
         if S.Under.Ground.Found and then Castle.Colony.Has_Stake then
            declare
               P : constant Vec3 := Top_Of (S.Under.Ground);
               Id : constant Natural := Castle.Colony.Fishing.At_Bank (P.X, P.Y);
            begin
               if Id > 0 then
                  return 6_000 + Id;
               end if;
            end;
         end if;
         return 0;
      end Bank_Key;

      Key : constant Natural :=
        (if Row_Hover > 0 then 1_000 + Row_Hover
         else (case S.Under.Kind is
                  when A_Person => 1_000 + S.Under.Index,
                  when A_Deer   => 2_000 + S.Under.Index,
                  when A_Zone   => 3_000 + S.Under.Index,
                  when A_House  => 4_000 + S.Under.Index,
                  when A_Cart   => 5_000 + S.Under.Index,
                  when A_Block | Nothing => Bank_Key));
   begin
      --  (a box held where it would be refused: why, at once, in place of what is under it)
      if not The_Menu.Open and then Warning /= "" then
         declare
            P : Panel := Begin_Tip (190.0);
         begin
            Wrapped (P, Warning, Ink_Bad, Indent => "");
            End_Tip (P);
         end;
         return;
      elsif not The_Menu.Open and then Bays > 0 then
         declare
            P : Panel := Begin_Tip (190.0);
            Need : constant Natural :=
              (if Tools.Extending and then Castle.Colony.Spare_Stable = 0 then Castle.Colony.Horse_Count
               else Castle.Colony.Stable_Demand);
         begin
            Wrapped (P, (if Tools.Extending then "Extend to" else "Stable with") & Bays'Image
                     & " stalls and pasture", Ink, Indent => "");
            if Need > Bays then
               Wrapped (P, "No room here for" & Natural'Image (Need - Bays) & " more", Ink_Dim, Indent => "");
            end if;
            End_Tip (P);
         end;
         return;
      elsif not The_Menu.Open and then Tools.Mode = Housing and then Castle.Actions.Housing_Pull
        and then Tools.Zone_Started and then S.Cursor.Found and then not Castle.UI.Wants_Mouse
      then
         Housing_Tip (Tools);
         return;
      end if;
      if The_Menu.Open or else not Tip_Due (Key) then
         return;
      end if;
      declare
         Sheet : constant Castle.Views.Sheet :=
           (if Key > 6_000 then Castle.Views.Fishing_Bank (Key - 6_000)
            elsif Key >= 5_000 then Castle.Views.Cart (Natural'Max (1, Key - 5_000))
            elsif Key >= 4_000 then Castle.Views.House (Key - 4_000)
            elsif Key >= 3_000 then Castle.Views.Zone (Key - 3_000)
            elsif Key >= 2_000 then Castle.Views.Deer (Key - 2_000)
            else Castle.Views.Person (Key - 1_000));
         P : Panel := Begin_Tip (190.0, Str (Sheet.Title));
      begin
         Lay_Sheet (P, Sheet);
         End_Tip (P);
      end;
   end Tip_Panel;

   ----------------------------------------------------------------- tools

   --  The colony's tools as a tree under one button (Castle.Actions.Designate): in the
   --  zoning state a button for each kind that can be zoned now, a dim line
   --  for each that cannot and why, and Remove.
   procedure Designate_Tree (P : in out Panel; Tools : in out Tool_State) is
      use Castle.Colony;
      procedure Kind (Name : String; M : Tool_Mode) is
      begin
         if Button (P, Name, On => Tools.Mode = M, Width => 62.0) then
            Tools.Mode := M;
            Tools.Zone_Started := False;
            Tools.Path_Started := False;
         end if;
      end Kind;
      --  (a kind that cannot be zoned now: its tool put away, and why said under the buttons)
      procedure Gone (M : Tool_Mode) is
      begin
         if Tools.Mode = M then
            Rest (Tools);
         end if;
      end Gone;
   begin
      if Button (P, "Designate", On => Tools.Designating) then
         Tools.Designating := not Tools.Designating;
         Tools.Mode := Look;
         Tools.Zone_Started := False;
         Tools.Path_Started := False;
      end if;
      if not Tools.Designating then
         return;
      end if;
      if not Has_Stake then
         Kind ("Homestake", Stake);
         return;
      end if;
      Kind ("Path", Path);
      Kind ("Road", Road);
      Kind ("Housing", Housing);
      if not One_Stockpile or else Stockpile_Count = 0 then
         Kind ("Stockpile", Stockpile);
      else
         Gone (Stockpile);
      end if;
      if Castle.Colony.Stockyard_Wanted then
         Kind ("Stockyard", Stockyard);
      else
         Gone (Stockyard);
      end if;
      if Castle.Colony.Stable_Wanted then
         Kind ("Stable", Stable);
      else
         Gone (Stable);
      end if;
      if not Has_Camp then
         Kind ("Campfire", Camp);
      else
         Gone (Camp);
      end if;
      Kind ("Remove", Remove);
      if One_Stockpile and then Stockpile_Count > 0 then
         Label (P, "Stockpile: placed", Ink_Dim);
      end if;
      if not Castle.Colony.Stockyard_Wanted then
         Label (P, "Stockyard: placed", Ink_Dim);
      end if;
      if not Castle.Colony.Stable_Wanted then
         Label (P, "Stable: placed", Ink_Dim);
      end if;
   end Designate_Tree;

   procedure Tools_Panel (Tools : in out Tool_State; Place_Held : Boolean) is
      Placing : constant Boolean := Tools.Place or else Place_Held;
      P : Panel := Begin_Panel (6.0, 6.0, 136.0, "Tools", From => Top_Right);
   begin
      if Button (P, "Dig", On => Tools.Mode = Edit and then not Placing, Width => 62.0) then
         Tools.Place := False;
         Tools.Mode := Edit;
      end if;
      if Button (P, "Place", On => Tools.Mode = Edit and then Placing, Width => 62.0) then
         Tools.Place := True;
         Tools.Mode := Edit;
      end if;
      Gap (P, 0.2);
      Label (P, "Brush", Ink_Dim);
      if Button (P, "25 cm", On => Tools.Brush = 1, Width => 40.0) then
         Tools.Brush := 1;
      end if;
      if Button (P, "1 m", On => Tools.Brush = 4, Width => 40.0) then
         Tools.Brush := 4;
      end if;
      if Button (P, "2 m", On => Tools.Brush = 8, Width => 40.0) then
         Tools.Brush := 8;
      end if;
      Gap (P, 0.2);
      Label (P, "Colony", Ink_Dim);
      if Castle.Actions.Designate then
         Designate_Tree (P, Tools);
      else
         if not Castle.Colony.Has_Stake then
            if Button (P, "Homestake", On => Tools.Mode = Stake) then
               Tools.Mode := Stake;
            end if;
         else
            if Button (P, "Path", On => Tools.Mode = Path, Width => 62.0) then
               Tools.Mode := Path;
            end if;
            if not Castle.Colony.One_Stockpile or else Castle.Colony.Stockpile_Count = 0 then
               if Button (P, "Stockpile", On => Tools.Mode = Stockpile, Width => 62.0) then
                  Tools.Mode := Stockpile;
               end if;
            elsif Tools.Mode = Stockpile then      --  (the stockpile is placed once)
               Tools.Mode := Path;
            end if;
            if not Castle.Colony.Has_Camp then
               if Button (P, "Campfire", On => Tools.Mode = Camp, Width => 62.0) then
                  Tools.Mode := Camp;
               end if;
            elsif Tools.Mode = Camp then
               Tools.Mode := Path;
            end if;
            if Button (P, "Housing", On => Tools.Mode = Housing, Width => 62.0) then
               Tools.Mode := Housing;
            end if;
            if Castle.Colony.Stockyard_Wanted then
               if Button (P, "Stockyard", On => Tools.Mode = Stockyard, Width => 62.0) then
                  Tools.Mode := Stockyard;
                  Tools.Zone_Started := False;
               end if;
            elsif Tools.Mode = Stockyard then      --  (the stockyard is zoned once)
               Tools.Mode := Path;
            end if;
            if Castle.Colony.Stable_Wanted then
               if Button (P, "Stable", On => Tools.Mode = Stable, Width => 62.0) then
                  Tools.Mode := Stable;
                  Tools.Zone_Started := False;
               end if;
            elsif Tools.Mode = Stable then         --  (the stable is placed once)
               Tools.Mode := Path;
            end if;
         end if;
      end if;
      case Tools.Mode is
         when Stake     => if Castle.Actions.Square_Stake then
                              Label (P, Img (Integer (Castle.Colony.Square_Side_New)) & " m square, a path round",
                                     Ink_Dim);
                              Label (P, "Z, X: turn it; click: found it", Ink_Dim);
                           else
                              Label (P, "click the ground", Ink_Dim);
                           end if;
         when Path      => Label (P, "click along the way", Ink_Dim);
                           Label (P, "Esc: stop", Ink_Dim);
         when Road      => Label (P, "2 m: click along the way", Ink_Dim);
                           Label (P, "Esc: stop", Ink_Dim);
         when Stockpile => if Castle.Colony.Box_Place then
                              Label (P, "10 x 10 m, with its path", Ink_Dim);
                              Label (P, "Z, X: turn it; click: put it", Ink_Dim);
                           elsif Castle.Colony.One_Stockpile then
                              Label (P, "click beside a path", Ink_Dim);
                              Label (P, "10 x 10 m, once", Ink_Dim);
                           else
                              Label (P, "click two corners", Ink_Dim);
                              Label (P, "beside a path", Ink_Dim);
                           end if;
         when Stockyard => if Castle.Colony.Yard_Box then
                              Label (P, "20 x 20 m, with its path", Ink_Dim);
                              Label (P, "Z, X: turn it; click: put it", Ink_Dim);
                           else
                              Label (P, "click two corners", Ink_Dim);
                              Label (P, "beside a path, 15 x 15 m", Ink_Dim);
                           end if;
         when Fisher_Hut =>
            Label (P, "Hut, 7 x 7 m, Z / X to turn", Ink_Dim);
         when Stable    =>
            if Castle.Colony.Spare_Stable /= 0 then
               Label (P, "Click a stable to extend", Ink_Dim);
            elsif Castle.Colony.Stable_Capacity (Castle.Colony.Stable) in 2 .. Castle.Colony.Horse_Count - 1 then
               Label (P, "Click stable to extend", Ink_Dim);
               Label (P, "or ground for another", Ink_Dim);
            else
               Label (P, "2 to 5 stalls and pasture", Ink_Dim);
            end if;
                           Label (P, "Z, X: turn it; click: put it", Ink_Dim);
         when Camp      => Label (P, "click the fire's place", Ink_Dim);
                           Label (P, "7 x 7 m, on level grass", Ink_Dim);
         when Housing   => if Castle.Actions.Housing_Pull then
                              Label (P, "click, pull its path, click", Ink_Dim);
                              Label (P, "Z, X: " & (case Tools.Rows mod 3 is
                                                       when 0 => "this side",
                                                       when 1 => "the other side",
                                                       when others => "both sides"), Ink_Dim);
                           else
                              Label (P, "click beside a path,", Ink_Dim);
                              Label (P, "then pull along it", Ink_Dim);
                           end if;
         when Unzone    => Label (P, "click the other corner:", Ink_Dim);
                           Label (P, "housing in it is taken out", Ink_Dim);
         when Remove    => if Tools.Zone_Started then
                              Label (P, "click the other corner:", Ink_Dim);
                              Label (P, "housing in it is taken out", Ink_Dim);
                           else
                              Label (P, "click a path, a stockpile,", Ink_Dim);
                              Label (P, "housing or a hovel", Ink_Dim);
                           end if;
         when Look      => if Tools.Designating then
                              Label (P, "pick what to designate", Ink_Dim);
                              Label (P, "Esc: leave", Ink_Dim);
                           end if;
         when Edit      => null;
      end case;
      if Placing and then Tools.Mode = Edit then
         Gap (P, 0.2);
         Label (P, "Material", Ink_Dim);
         for I in Palette'Range loop
            if Button (P, Pretty (Palette (I)), On => Tools.Pick = I, Width => 62.0) then
               Tools.Pick := I;
            end if;
         end loop;
      end if;
      End_Panel (P);
   end Tools_Panel;

   ---------------------------------------------------------------- ground

   procedure Ground_Panel (W : World; S : Status) is
      H : Castle.World_Blocks.Hit renames S.Cursor;
   begin
      if not H.Found then
         return;
      end if;
      declare
         Xm  : constant Float := (Float (H.X) + 0.5) * 0.25;
         Ym  : constant Float := (Float (H.Y) + 0.5) * 0.25;
         Top : constant Float := Float (H.Z + 1) * 0.25;
         M   : constant Material := Castle.World_Blocks.Block_At (H.X, H.Y, H.Z).Mat;
         Depth, Yield : Float;
         Moist : constant Float := Castle.Fields.Sample (W.Moisture.all, Xm, Ym);
         P : Panel := Begin_Panel (6.0, 6.0, 150.0, Pretty (M), From => Bottom_Left);
      begin
         Castle.Geology.Well_Info (W, Xm, Ym, Depth, Yield);
         Value (P, "At", Img (Xm, 0) & ", " & Img (Ym, 0));
         Value (P, "Height", Img (Top, 2) & " m");
         if Is_Ore (M) then
            Label (P, "Ore", Ink_Strong);
         end if;
         Bar (P, "Well: water at " & Metres (Depth), Yield,
              (if Yield > 0.6 then Bar_Blue elsif Yield > 0.3 then Bar_Amber else Bar_Red),
              (if Yield > 0.6 then "good" elsif Yield > 0.3 then "fair" else "poor"));
         Bar (P, "Moisture", Moist, Bar_Green, Img (Moist * 100.0, 0) & " %");
         End_Panel (P);
      end;
   end Ground_Panel;

   ----------------------------------------------------------------- debug

   procedure Debug_Panel (St : Stats) is
      P : Panel := Begin_Panel (6.0, 6.0, 150.0, "Debug", From => Bottom_Right);
   begin
      Value (P, "Frame rate", Img (St.Fps, 0) & " fps");
      Value (P, "GPU", Img (St.Gpu_Ms, 2) & " ms");
      Value (P, "CPU", Img (St.Cpu_Ms, 2) & " ms (max " & Img (St.Cpu_Max, 1) & ")",
             (if St.Cpu_Max > 33.0 then Ink_Bad else Ink));
      Separator (P);
      Value (P, "Stacks loaded", Img (St.Stacks));
      Value (P, "Quads", Img (Float (St.Quads) / 1.0E6, 2) & " M");
      Value (P, "Streaming", Img (St.Streaming));
      Value (P, "Edits", Img (St.Edits));
      Value (P, "Water awake", Img (St.Awake) & " of" & St.Simulated'Image);
      Value (P, "UI quads", Img (Quad_Count + 1));   --  this line's own count is near enough
      End_Panel (P);
   end Debug_Panel;

   ---------------------------------------------------------------- survey

   procedure Survey_Panel (W : World; S : Status) is
      Show : constant := 10;
      type Pick_List is array (1 .. Show) of Natural;
      Best : Pick_List := [others => 0];
      Dist : array (1 .. Show) of Float := [others => Float'Last];
      Cols : constant Columns :=
        [(56.0, Left), (34.0, Right), (14.0, Centre), (34.0, Right), (24.0, Centre)];
      P : Panel := Begin_Panel (162.0, 6.0, Table_W (Cols) + 10.0, "Survey: nearest deposits");
   begin
      if W.Deposits /= null then
         for K in W.Deposits'Range loop
            declare
               D : constant Float :=
                 Sqrt ((W.Deposits (K).Cx - S.Focus_X) ** 2 + (W.Deposits (K).Cy - S.Focus_Y) ** 2);
            begin
               for I in Best'Range loop
                  if D < Dist (I) then
                     for J in reverse I + 1 .. Show loop
                        Best (J) := Best (J - 1);
                        Dist (J) := Dist (J - 1);
                     end loop;
                     Best (I) := K;
                     Dist (I) := D;
                     exit;
                  end if;
               end loop;
            end;
         end loop;
      end if;
      declare
         T : Table := Begin_Table (P, Cols);
      begin
         Header (T, "Kind");
         Header (T, "Away");
         Header (T, "");
         Header (T, "Ore m3");
         Header (T, "Rich");
         for I in Best'Range loop
            exit when Best (I) = 0;
            declare
               D : Deposit renames W.Deposits (Best (I));
               Rich : constant String :=
                 (if D.Gold_Vol > 0.0 and then D.Silver_Vol > 0.0 then "Ag Au"
                  elsif D.Gold_Vol > 0.0 then "Au"
                  elsif D.Silver_Vol > 0.0 then "Ag" else "-");
            begin
               Cell (T, Kind_Name (D.Kind));
               Cell (T, Img (Dist (I), 0) & " m");
               Cell (T, Compass (D.Cx - S.Focus_X, D.Cy - S.Focus_Y), Ink_Dim);
               Cell (T, Img (D.Reserves, 0));
               Cell (T, Rich, (if Rich = "-" then Ink_Dim else Ink_Strong));
            end;
         end loop;
         End_Table (P, T);
      end;
      Label (P, "Developer view: shows the unfound", Ink_Dim);
      End_Panel (P);
   end Survey_Panel;

   ------------------------------------------------------------------ help

   procedure Help_Panel is
      type Pair is record
         Key, What : access constant String;
      end record;
      K1  : aliased constant String := "W A S D, arrows";   D1  : aliased constant String := "pan";
      K2  : aliased constant String := "Middle drag";        D2  : aliased constant String := "grab the ground";
      K3  : aliased constant String := "Q / E, right drag";  D3  : aliased constant String := "turn";
      K4  : aliased constant String := "R / F, PgUp / PgDn"; D4  : aliased constant String := "tilt";
      K5  : aliased constant String := "Wheel, + / -";       D5  : aliased constant String := "zoom";
      K6  : aliased constant String := "Home";               D6  : aliased constant String := "reset the view";
      K7  : aliased constant String := "[ and ]";            D7  : aliased constant String := "scrub hours";
      K8  : aliased constant String := ", and .";            D8  : aliased constant String := "scrub days";
      K9  : aliased constant String := "Left click";         D9  : aliased constant String := "dig, or the tool in hand";
      K10 : aliased constant String := "Ctrl + left click";  D10 : aliased constant String := "place on the face";
      K11 : aliased constant String := "B / M";              D11 : aliased constant String := "brush size / material";
      K12 : aliased constant String := "F5 / F9";            D12 : aliased constant String := "quick save / load";
      K13 : aliased constant String := "F12";                D13 : aliased constant String := "screenshot";
      K14 : aliased constant String := "F1 F2 F3 / F4";      D14 : aliased constant String := "these panels / hide all";
      K15 : aliased constant String := "F6 / F7 / F8";       D15 : aliased constant String := "routes / walking / wells";
      K16 : aliased constant String := "Space, 1 2 3";       D16 : aliased constant String := "pause, speed";
      K17 : aliased constant String := "Tab";                D17 : aliased constant String := "the band";
      K18 : aliased constant String := "Esc";                D18 : aliased constant String := "cancel; then quit";
      K19 : aliased constant String := "Point at";           D19 : aliased constant String := "a person, zone, deer: what it is";
      K20 : aliased constant String := "Right click";        D20 : aliased constant String := "what you may do with it";
      K21 : aliased constant String := "F10 / F11";          D21 : aliased constant String := "interface smaller / larger";
      K22 : aliased constant String := "H";                  D22 : aliased constant String := "houses open: as looked at / all / none";
      K23 : aliased constant String := "Z / X";              D23 : aliased constant String := "turn what is held to be put down";
      Rows : constant array (1 .. 23) of Pair :=
        [(K1'Access, D1'Access), (K2'Access, D2'Access), (K3'Access, D3'Access), (K4'Access, D4'Access),
         (K5'Access, D5'Access), (K6'Access, D6'Access), (K7'Access, D7'Access), (K8'Access, D8'Access),
         (K9'Access, D9'Access), (K23'Access, D23'Access), (K10'Access, D10'Access), (K11'Access, D11'Access),
         (K12'Access, D12'Access),
         (K13'Access, D13'Access), (K14'Access, D14'Access), (K15'Access, D15'Access), (K22'Access, D22'Access),
         (K16'Access, D16'Access), (K17'Access, D17'Access), (K18'Access, D18'Access),
         (K19'Access, D19'Access), (K20'Access, D20'Access), (K21'Access, D21'Access)];
      Cols : constant Columns := [(92.0, Left), (170.0, Left)];
      Wd   : constant Float := Table_W (Cols) + 10.0;
      P    : Panel := Begin_Panel
        (Float'Max (0.0, Float'Floor ((Screen_W / Scale - Wd) / 2.0)), 40.0, Wd, "Keys");
      T    : Table := Begin_Table (P, Cols);
   begin
      for R of Rows loop
         Cell (T, R.Key.all, Ink_Strong);
         Cell (T, R.What.all);
      end loop;
      End_Table (P, T);
      End_Panel (P);
   end Help_Panel;

   procedure Build
     (W     : World;
      S     : Status;
      St    : Stats;
      Tools : in out Tool_State;
      Show  : Shown)
   is
      --  At this width the 300-wide band crosses the 150-wide corner
      --  panels. Leave the Orders controls clear of extra status lines.
      Narrow_Orders : constant Boolean :=
        Show.Visible and then Show.Band and then Tools.Tab = Orders_Tab and then Castle.Colony.Has_Stake
        and then Screen_W / Scale < 6.0 + 150.0 + 300.0 + 6.0;
   begin
      Row_Hover := 0;
      --  (the zoning state follows the tool in hand, however it was taken up: a colony tool is
      --  held only in it, Dig and Place only out of it; with nothing in hand it is as it was left)
      if not Castle.Actions.Designate or else Tools.Mode = Edit then
         Tools.Designating := False;
      elsif Tools.Mode /= Look then
         Tools.Designating := True;
      end if;
      if Show.Visible then              --  the development panels (F4 hides them)
         Status_Panel (S, Tools, Weather_Bars => not Narrow_Orders);
         Tools_Panel (Tools, S.Place_Held);
         if Show.Band and then Castle.Colony.Has_Stake then
            Band_Panel (S, Tools);      --  under the tools
         end if;
         if not Narrow_Orders or else Screen_H / Scale - Last_Bottom >= 100.0 then
            Ground_Panel (W, S);
         end if;
         if Show.Debug then
            Debug_Panel (St);
         end if;
         if Show.Survey then
            Survey_Panel (W, S);
         end if;
         if Show.Help then
            Help_Panel;
         end if;
      end if;
      --  the game's own: none of it needs the panels
      Note_Panel (Tools, S.Seconds);
      if Tools.Mode /= Housing or else not Tools.Zone_Started then
         Tools.Preview_Homes.Ready := False;
      end if;
      Tip_Panel
        (S, Tools,
         (if ((Tools.Mode = Stockpile and then Castle.Colony.Box_Place)
              or else (Tools.Mode = Stockyard and then Castle.Colony.Yard_Box)
              or else Tools.Mode in Stable | Fisher_Hut
              or else (Tools.Mode = Stake and then Castle.Actions.Square_Stake and then not Castle.Colony.Has_Stake)
              or else (Tools.Mode = Housing and then Castle.Actions.Housing_Pull and then Tools.Zone_Started)
              or else (Tools.Mode in Path | Road and then Tools.Path_Started and then Castle.Actions.Path_Marks))
            and then not Castle.UI.Wants_Mouse
          then Str (Tools.Warn) else ""));
      if The_Menu.Open then
         Menu_Popup (Tools);            --  last: over everything
      end if;
      if S.Show_Cursor then
         Pointer (S.Mouse_X, S.Mouse_Y);
      end if;
   end Build;

end Castle.HUD;
