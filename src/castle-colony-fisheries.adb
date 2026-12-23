with Castle.Fields;

separate (Castle.Colony)
package body Fisheries is
   package Nav renames Castle.Nav;
   use type Castle.Maps.Kind_Access;
   use type Castle.Maps.Dir_Access;
   use type Castle.Maps.Water_Kind;
   use type Shore.Verdict;
   package FH renames Castle.Fisher_Huts;
   use type FH.Worksites.Verdict;

   type Conflict is (Clear, Unavailable, No_Space, Other_Land, Road, Building, Parked, Taken, Unsafe, Missing, Started);
   Last : Conflict := Clear;
   Surveyed : Shore.Verdict := Shore.Suitable;

   function Present return Boolean is
     (for some Z in 1 .. N_Zones => Zones (Z).Kind = Fisher_Zone);

   function Site_At (Z : Positive) return Shore.Site is
     (if Z <= N_Zones and then Zones (Z).Kind = Fisher_Zone then Zones (Z).Shore
      else (Result => Shore.No_Lake, others => <>));

   function Hut_At (Z : Positive) return Natural is
   begin
      if Hut_Zone (Z) then
         for H in 1 .. N_Houses loop
            if Houses (H).Zone = Z then
               return H;
            end if;
         end loop;
      end if;
      return 0;
   end Hut_At;

   function Has_Rack (H : Positive) return Boolean is
     (H <= N_Houses and then Houses (H).Smoking_Rack);

   function Worker (H : Positive) return Natural is (if H <= N_Houses then Houses (H).Fisher else 0);

   function Collector (H : Positive) return Natural is
     (if On_Hooks (H) > 0 then Lake_Collections.Claimant (H) else 0);

   function On_Hooks (H : Positive) return Natural is
     (if H <= N_Houses then Houses (H).Hooked else 0);

   function Has_Catch (H : Positive) return Boolean is
     (H <= N_Houses and then Hut_Zone (Houses (H).Zone)
      and then (Houses (H).Hooked > 0 or else (for some R of Poles =>
                    R.Lake = Houses (H).Zone and then AG.On_Line (R))));

   function Post_Of (I : Positive) return Natural is
   begin
      for H in 1 .. N_Houses loop
         if Houses (H).Fisher = I then
            return H;
         end if;
      end loop;
      return 0;
   end Post_Of;

   function Paused (H : Positive) return Boolean is (H <= N_Houses and then Houses (H).Lake_Paused);

   procedure Set_Paused (Z : Positive; Pause : Boolean; Changed : out Boolean) is
      H : constant Natural := Hut_At (Z);
   begin
      Changed := H > 0 and then Has_Rack (H) and then Houses (H).Built and then not Houses (H).Raze
        and then Pause /= Paused (H);
      if Changed then
         Houses (H).Lake_Paused := Pause;
         if Pause and then Worker (H) > 0 then
            Lake_Posts.Leave (Worker (H));
         end if;
         Zones_Ver := Zones_Ver + 1;
      end if;
   end Set_Paused;

   function Layout (H : Positive) return FH.Plan is
     (FH.Design (Zones (Houses (H).Zone).Shore));

   function Available return Boolean is
     (Stake_Set and then Camp_Set and then River_Map.Kind /= null and then River_Map.Down /= null);

   --  A cheap menu hint only. Do not run pathfinding on pointer motion.
   function Nearby (X, Y : Float) return Boolean is
      use Castle.Fields;
      Radius : constant Integer := Integer (Float'Ceiling (Shore.Bank_Offset_M + FB.Radius_M)) + 1;
      Cx : constant Integer := Integer (Float'Floor (X));
      Cy : constant Integer := Integer (Float'Floor (Y));
   begin
      if Available and then Cx in 0 .. N - 1 and then Cy in 0 .. N - 1 then
         for J in Integer'Max (0, Cy - Radius) .. Integer'Min (N - 1, Cy + Radius) loop
            for I in Integer'Max (0, Cx - Radius) .. Integer'Min (N - 1, Cx + Radius) loop
               if River_Map.Kind (Idx (I, J)) = Castle.Maps.Lake then
                  return True;
               end if;
            end loop;
         end loop;
      end if;
      return False;
   end Nearby;

   --  The accepted land is the whole turned square, even at its corners.
   --  The metre in front stays public for the walk to the shore. Use
   --  quarter-metre block centres and the same axes on a cold load.
   Half : constant := Shore.Lot_M * 0.5;
   Reach : constant := Integer (Shore.Lot_M * 4.0);
   subtype Rows is Run_List (1 .. 2 * Reach + 1);
   procedure Footprint (S : Shore.Site; Ground : out Rows; Count : out Natural) is
      Cx : constant Integer := B (S.Centre.X);
      Cy : constant Integer := B (S.Centre.Y);
      Top : constant Integer_16 := Integer_16 (S.Centre.Z * 4.0) - 1;
   begin
      Count := 0;
      for Y in Cy - Reach .. Cy + Reach loop
         declare
            First : Integer := Cx + Reach + 1;
            Last_X : Integer := Cx - Reach - 1;
         begin
            for X in Cx - Reach .. Cx + Reach loop
               declare
                  D : constant Vec3 := (Float (X - Cx) * 0.25 + 0.125, Float (Y - Cy) * 0.25 + 0.125, 0.0);
               begin
                  if abs Dot (D, S.U) < Half and then abs Dot (D, S.V) < Half then
                     First := Integer'Min (First, X);
                     Last_X := X;
                  end if;
               end;
            end loop;
            if Last_X >= First then
               Count := Count + 1;
               Ground (Count) := (Integer_16 (Y), Integer_16 (First), Integer_16 (Last_X), Top);
            end if;
         end;
      end loop;
   end Footprint;

   function Occupied (S : Shore.Site; Except : Natural := 0) return Boolean is
     (for some Z in 1 .. N_Zones =>
        Z /= Except and then Zones (Z).Kind = Fisher_Zone
        and then (Zones (Z).Shore.Stand.Feet = S.Stand.Feet or else Zones (Z).Shore.Stand.Target = S.Stand.Target));

   --  Fitted walls are replayed after loading. Verify their cost
   --  before any block is written, including when a crew is taking
   --  the frame back down and some of its timber is lying loose.
   function Paid (H : Positive) return Boolean is
      House : House_Rec renames Houses (H);
      Used : Per_Kind := [others => 0];
      use type CB.House;
   begin
      if House.F /= FH.Design (Zones (House.Zone).Shore).Frame
        or else House.Placed > House.Total or else (House.Placed > 0 and then not House.Pad_Done)
        or else (House.Built and then (House.Raze or else House.Placed /= House.Total))
        or else (House.Smoking_Rack and then House.Placed /= House.Total)
        or else not Lake_Posts.Valid (H) or else not Lake_Work.Valid (H)
        or else House.Furnished or else House.Stool or else H = Shop or else H = Store_House
      then
         return False;
      end if;
      Blueprint_Of (H);
      for J in 1 .. House.Placed loop
         declare
            K : constant Item_Kind := Kind_Of (BP (J));
         begin
            Used (K) := Used (K) + 1;
         end;
      end loop;
      for K in Item_Kind loop
         if K in Wood | Straw and then
           (House.Got (K) > House.Takes (K)
            or else Used (K) + House.Lying (K) > House.Got (K) * Blocks_Per (K))
         then
            return False;
         end if;
      end loop;
      return True;
   end Paid;

   function Valid return Boolean is
      Ground : Rows;
      Count : Natural;
   begin
      for Z in 1 .. N_Zones loop
         if Zones (Z).Kind = Fisher_Zone then
            declare
               R : Zone_Rec renames Zones (Z);
               S : Shore.Site renames R.Shore;
               H : constant Natural := Hut_At (Z);
            begin
               if not Stake_Set or else not Camp_Set or else S.Result /= Shore.Suitable
                 or else R.Cells /= 0 or else R.Yard or else R.Leaving or else R.Purpose /= No_Purpose
                 or else R.Placed or else Occupied (S, Z)
                 or else R.Built /= (H > 0 and then Houses (H).Built)
                 or else (H > 0 and then not Paid (H))
                 or else (H > 0 and then (for some J in H + 1 .. N_Houses => Houses (J).Zone = Z))
               then
                  return False;
               end if;
               Footprint (S, Ground, Count);
               if Count = 0 or else Count /= R.N or else R.First + Count > N_Runs
                 or else R.Turn /= Arctan (S.U.Y, S.U.X)
               then
                  return False;
               end if;
               for K in 1 .. Count loop
                  if Runs (R.First + K) /= Ground (K) then
                     return False;
                  end if;
               end loop;
            end;
         end if;
      end loop;
      return True;
   end Valid;

   function Room return Natural is
   begin
      for Z in 1 .. N_Zones loop
         if Zones (Z).Kind = Stockpile_Zone and then Zones (Z).N = 0
           and then Zones (Z).Cells = 0 and then not Zones (Z).Leaving
         then
            return Z;
         end if;
      end loop;
      return (if Zone_Room then N_Zones + 1 else 0);
   end Room;

   procedure Inspect (X, Y : Float; Way : Shore.Front_Way; S : out Shore.Site;
                      Ground : out Rows; Count, Slot : out Natural) is
   begin
      Count := 0;
      Slot := Room;
      S := (Result => Shore.Unheld, others => <>);
      Last := Clear;
      Surveyed := Shore.Suitable;
      if not Available then
         Last := Unavailable;
         return;
      end if;
      S := Shore.Survey (River_Map, X, Y, Way, Own_Region);
      Surveyed := S.Result;
      if Surveyed /= Shore.Suitable then
         return;
      end if;
      Footprint (S, Ground, Count);
      if Slot = 0 or else Count = 0 or else N_Runs + Count > Max_Zone_Runs then
         Last := No_Space;
         return;
      end if;
      for K in 1 .. Count loop
         declare
            By : constant Integer := Integer (Ground (K).Y);
         begin
            for Bx in Integer (Ground (K).X0) .. Integer (Ground (K).X1) loop
               if Zone_Of_Block (Bx, By) > 0 then
                  Last := Other_Land;
               elsif House_On_Block (Bx, By) > 0 then
                  Last := Building;
               elsif Near_Path (Float (Bx) * 0.25 + 0.125, Float (By) * 0.25 + 0.125, 0.0) then
                  Last := Road;
               elsif Cart_On_Block (Bx, By) then
                  Last := Parked;
               end if;
               if Last /= Clear then
                  return;
               end if;
            end loop;
         end;
      end loop;
      if Occupied (S) then
         Last := Taken;
      end if;
   end Inspect;

   function Preview (X, Y : Float; Way : Shore.Front_Way) return Shore.Site is
      S : Shore.Site;
      Ground : Rows;
      Count, Slot : Natural;
   begin
      Inspect (X, Y, Way, S, Ground, Count, Slot);
      return S;
   end Preview;

   procedure Reserve (X, Y : Float; Way : Shore.Front_Way; Z : out Natural) is
      S : Shore.Site;
      Origin : Vec3;
      Trip, Home : Nav.Route;
      Ground : Rows;
      Count, Slot : Natural;
   begin
      Z := 0;
      Inspect (X, Y, Way, S, Ground, Count, Slot);
      if Last /= Clear or else Surveyed /= Shore.Suitable then
         return;
      end if;
      Shore.Approach (River_Map, S, Own_Region, Trip, Home, Surveyed);
      if Surveyed /= Shore.Suitable then
         return;
      elsif not Square_Footing (Origin) then
         Surveyed := Shore.No_Return;
         return;
      end if;
      Shore.Village_Access (River_Map, S, Origin, Own_Region, Trip, Home, Surveyed,
                            Weight => Nav.Heuristic_Weight * (if Path_Pull then Path_Pull_X else 1.0));
      if Surveyed /= Shore.Suitable then
         return;
      end if;
      if FH.Worksites.Access_To_Work (FH.Design (S), Own_Region, Stand_Off_B) /= FH.Worksites.Clear then
         Last := Unsafe;
         return;
      end if;
      --  Only now commit land. No floor, storage, tools or occupant
      --  materialise when the player issues a building order.
      Z := Slot;
      N_Zones := Natural'Max (N_Zones, Z);
      Zones (Z) := (Kind => Fisher_Zone, Shore => S, Built => False, First => N_Runs,
                    N => Count, Turn => Arctan (S.U.Y, S.U.X), others => <>);
      for K in 1 .. Count loop
         Runs (N_Runs + K) := Ground (K);
      end loop;
      N_Runs := N_Runs + Count;
      Measure_Zone (Z);
      Zones_Ver := Zones_Ver + 1;
   end Reserve;

   procedure Withdraw (Z : Positive; Removed : out Boolean) is
   begin
      Removed := False;
      Surveyed := Shore.Suitable;
      if Z > N_Zones or else Zones (Z).Kind /= Fisher_Zone then
         Last := Missing;
      elsif Zones (Z).Built or else Hut_At (Z) /= 0 then
         Last := Started;
      else
         Release_Ground (Z);
         Zones (Z) := (Kind => Stockpile_Zone, First => N_Runs, others => <>);
         if Z = N_Zones then
            N_Zones := N_Zones - 1;
         end if;
         Zones_Ver := Zones_Ver + 1;
         Last := Clear;
         Removed := True;
      end if;
   end Withdraw;

   function Refusal return String is
     (case Last is
         when Clear       => (if Surveyed = Shore.Suitable then "" else Shore.Feedback (Surveyed)),
         when Unavailable => "Place the village square first",
         when No_Space    => "There is no room for another lot",
         when Other_Land  => "This lot overlaps land already in use",
         when Road        => "Keep the hut off the path",
         when Building    => "The hut would overlap a building",
         when Parked      => "Move the cart clear of this lot",
         when Unsafe      => "The roofers need safe ground on both sides of the hut",
         when Taken       => "Another hut uses this fishing place",
         when Missing     => "There is no hut order here",
         when Started     => "Work on this hut has begun");
end Fisheries;
